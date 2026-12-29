import 'dart:typed_data';

/// Remembers an H.264 stream from its last full picture on. A video player can only start
/// there, so one that joins later (full screen, a page that was left and opened again) gets
/// [replay] first and then the live stream.
class H264Tail {
  /// More than this without a full picture isn't kept.
  static const _max = 32 << 20;

  Uint8List _b = Uint8List(1 << 16);
  int _len = 0;
  int _scan = 0; // looked for unit starts up to here
  int _unit = -1; // where the current unit starts, and its type
  int _type = -1;
  List<int> _sps = const [], _pps = const [];
  bool _lost = false;

  /// What a new player needs before the live stream.
  Uint8List get replay => _lost ? Uint8List.fromList([..._sps, ..._pps]) : Uint8List.fromList(Uint8List.sublistView(_b, 0, _len));

  void add(Uint8List d) {
    if (_len + d.length > _b.length) {
      final n = Uint8List((_len + d.length) * 2)..setRange(0, _len, _b);
      _b = n;
    }
    _b.setRange(_len, _len + d.length, d);
    _len += d.length;
    var i = _scan;
    while (i + 3 < _len) {
      if (_b[i + 2] > 1) {
        i += 3;
      } else if (_b[i] == 0 && _b[i + 1] == 0 && _b[i + 2] == 1) {
        i = _start(i > 0 && _b[i - 1] == 0 ? i - 1 : i, i + 3);
      } else {
        i++;
      }
    }
    _scan = i;
    if (_len > _max) {
      // Only the last bytes, to still find the next unit.
      _lost = true;
      final cut = _len - 4;
      _b.setRange(0, 4, _b, cut);
      _len = 4;
      _scan = _scan > cut ? _scan - cut : 0;
      _unit = -1;
    }
  }

  /// A unit starts at [at], its type byte is at [head]. Returns where to look on.
  int _start(int at, int head) {
    final type = _b[head] & 31;
    if (_unit >= 0) {
      if (_type == 7) {
        _sps = _b.sublist(_unit, at);
        _pps = const [];
      } else if (_type == 8) {
        _pps = [..._pps, ..._b.sublist(_unit, at)];
      }
    }
    final before = _type;
    _type = type;
    _unit = at;
    if (type != 5 || before == 5 || (_sps.isEmpty && !_lost)) return head;
    // A full picture: everything before it can go, except what describes the stream.
    final front = [..._sps, ..._pps];
    final rest = _len - at;
    final n = Uint8List((front.length + rest) * 2 + (1 << 16))
      ..setRange(0, front.length, front)
      ..setRange(front.length, front.length + rest, _b, at);
    _b = n;
    _len = front.length + rest;
    _unit = front.length;
    _lost = false;
    return front.length + head - at;
  }
}

/// Says "this picture is complete" in an H.264 stream. Without it a player waits for the start
/// of the next picture, so the last one before a screen stands still would not show.
const kPictureEnd = [0, 0, 0, 1, 9, 0xf0];

/// Filler that every decoder skips, sent before anything else. The video player reads 32 KB
/// before it starts, and a still, simple screen may never send that much.
final kFiller = Uint8List(66 << 10)
  ..fillRange(0, 66 << 10, 0xff)
  ..setAll(0, [0, 0, 0, 1, 12])
  ..last = 0x80;

/// Takes scrcpy's packets apart (a 12-byte header before each: time and flags, then the size),
/// and gives back the plain H.264 stream with [kPictureEnd] after every picture.
class ScrcpyPackets {
  var _b = Uint8List(0);

  Uint8List add(Uint8List d) {
    final b = _b.isEmpty
        ? d
        : (Uint8List(_b.length + d.length)
            ..setAll(0, _b)
            ..setAll(_b.length, d));
    final out = BytesBuilder(copy: false);
    var at = 0;
    while (b.length - at >= 12) {
      final size = ByteData.sublistView(b, at + 8, at + 12).getUint32(0);
      if (b.length - at - 12 < size) break;
      final config = b[at] & 0x40 != 0;
      out.add(Uint8List.sublistView(b, at + 12, at + 12 + size));
      if (!config) out.add(kPictureEnd);
      at += 12 + size;
    }
    _b = Uint8List.fromList(Uint8List.sublistView(b, at));
    return out.takeBytes();
  }
}
