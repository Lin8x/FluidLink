import 'dart:convert';
import 'dart:typed_data';

/// What the phone sends while it uses a computer: small binary messages, each with its type in
/// the first byte. Positions are 0..65535 across the computer's screen, keys are X11 key symbols
/// (every system's keyboard is mapped from those), and 120 is one notch of the mouse wheel.
sealed class PcInput {
  const PcInput();

  /// Moving, clicking and typing, which the computer's owner can turn off.
  bool get controls => true;
  Uint8List encode();
}

class PcMove extends PcInput {
  final int x, y;
  const PcMove(this.x, this.y);
  @override
  Uint8List encode() =>
      (ByteData(5)
            ..setUint8(0, 1)
            ..setUint16(1, x.clamp(0, 65535))
            ..setUint16(3, y.clamp(0, 65535)))
          .buffer
          .asUint8List();
}

class PcButton extends PcInput {
  static const left = 1, middle = 2, right = 3;
  final int button;
  final bool down;
  const PcButton(this.button, this.down);
  @override
  Uint8List encode() => Uint8List.fromList([2, button, down ? 1 : 0]);
}

class PcWheel extends PcInput {
  final int dx, dy;
  const PcWheel(this.dx, this.dy);
  @override
  Uint8List encode() =>
      (ByteData(5)
            ..setUint8(0, 3)
            ..setInt16(1, dx.clamp(-2400, 2400))
            ..setInt16(3, dy.clamp(-2400, 2400)))
          .buffer
          .asUint8List();
}

class PcKey extends PcInput {
  final int sym;
  final bool down;
  const PcKey(this.sym, this.down);
  @override
  Uint8List encode() =>
      (ByteData(6)
            ..setUint8(0, 4)
            ..setUint32(1, sym)
            ..setUint8(5, down ? 1 : 0))
          .buffer
          .asUint8List();
}

class PcText extends PcInput {
  final String text;
  const PcText(this.text);
  @override
  Uint8List encode() {
    // Short pieces, never cut inside a character.
    final b = BytesBuilder();
    final r = text.runes.toList();
    for (var i = 0; i < r.length; i += 200) {
      final t = utf8.encode(String.fromCharCodes(r.skip(i).take(200)));
      b
        ..add([5, t.length >> 8, t.length & 255])
        ..add(t);
    }
    return b.toBytes();
  }
}

/// This frame arrived: the computer sends more only when earlier ones did.
class PcAck extends PcInput {
  final int seq;
  const PcAck(this.seq);
  @override
  bool get controls => false;
  @override
  Uint8List encode() =>
      (ByteData(5)
            ..setUint8(0, 6)
            ..setUint32(1, seq))
          .buffer
          .asUint8List();
}

class PcPickScreen extends PcInput {
  final int index;
  const PcPickScreen(this.index);
  @override
  bool get controls => false;
  @override
  Uint8List encode() => Uint8List.fromList([7, index]);
}

/// The phone's video player started over and needs a full picture.
class PcRefresh extends PcInput {
  const PcRefresh();
  @override
  bool get controls => false;
  @override
  Uint8List encode() => Uint8List.fromList([8]);
}

/// Puts the messages together again from however the network cut them.
class PcInputReader {
  Uint8List _rest = Uint8List(0);

  /// Throws a [FormatException] for anything that isn't a message.
  List<PcInput> add(List<int> data) {
    final b = Uint8List(_rest.length + data.length)
      ..setAll(0, _rest)
      ..setAll(_rest.length, data);
    final v = ByteData.sublistView(b);
    final out = <PcInput>[];
    var i = 0;
    while (i < b.length) {
      final left = b.length - i;
      final need = switch (b[i]) {
        1 || 3 || 6 => 5,
        2 => 3,
        4 => 6,
        5 => left < 3 ? 3 : 3 + v.getUint16(i + 1),
        7 => 2,
        8 => 1,
        _ => throw const FormatException('Unknown message'),
      };
      if (left < need) break;
      out.add(switch (b[i]) {
        1 => PcMove(v.getUint16(i + 1), v.getUint16(i + 3)),
        2 => PcButton(b[i + 1], b[i + 2] != 0),
        3 => PcWheel(v.getInt16(i + 1), v.getInt16(i + 3)),
        4 => PcKey(v.getUint32(i + 1), b[i + 5] != 0),
        5 => PcText(utf8.decode(Uint8List.sublistView(b, i + 3, i + need), allowMalformed: true)),
        6 => PcAck(v.getUint32(i + 1)),
        7 => PcPickScreen(b[i + 1]),
        _ => const PcRefresh(),
      });
      i += need;
    }
    _rest = Uint8List.fromList(Uint8List.sublistView(b, i));
    return out;
  }
}

/// What the computer sends: frames of VP9 video, and JSON about the screen before the first frame
/// and whenever it changes. [kind] (0 frame, 1 JSON), a flag for full pictures, the frame's
/// number, the length, then the data.
class PcPacket {
  static const head = 10;
  final int kind, seq;
  final bool full;
  final Uint8List data;
  const PcPacket(this.kind, this.data, {this.seq = 0, this.full = false});
  PcPacket.info(Map info) : this(1, utf8.encode(jsonEncode(info)));

  Map get info => jsonDecode(utf8.decode(data)) as Map;

  Uint8List encode() {
    final b = Uint8List(head + data.length);
    ByteData.sublistView(b)
      ..setUint8(0, kind)
      ..setUint8(1, full ? 1 : 0)
      ..setUint32(2, seq)
      ..setUint32(6, data.length);
    b.setAll(head, data);
    return b;
  }
}

class PcPacketReader {
  static const _max = 32 << 20;
  final _b = BytesBuilder(copy: false);
  int _need = PcPacket.head;

  List<PcPacket> add(List<int> data) {
    _b.add(data);
    if (_b.length < _need) return const [];
    final b = _b.takeBytes();
    final v = ByteData.sublistView(b);
    final out = <PcPacket>[];
    var i = 0;
    _need = PcPacket.head;
    while (b.length - i >= PcPacket.head) {
      final len = v.getUint32(i + 6);
      if (b[i] > 1 || len > _max) throw const FormatException('Not a screen');
      if (b.length - i < PcPacket.head + len) {
        _need = PcPacket.head + len;
        break;
      }
      final at = i + PcPacket.head;
      out.add(PcPacket(b[i], Uint8List.fromList(Uint8List.sublistView(b, at, at + len)), seq: v.getUint32(i + 2), full: b[i + 1] != 0));
      i = at + len;
    }
    if (i < b.length) _b.add(Uint8List.sublistView(b, i));
    return out;
  }
}

/// How much to send: less as soon as frames take long to arrive, slowly more when they don't.
class PcRate {
  final int most;
  int kbps;
  final _sent = <int, int>{};
  int _changed = 0, _good = 0;
  PcRate(this.most) : kbps = most;

  void sent(int seq, int ms) => _sent[seq] = ms;

  /// Frame [seq] arrived there. True when [kbps] changed.
  bool arrived(int seq, int ms) {
    final t = _sent.remove(seq);
    _sent.removeWhere((s, _) => s < seq);
    if (t == null) return false;
    final took = ms - t, was = kbps;
    if (took > 350) {
      _good = ms;
      if (ms - _changed > 700) {
        kbps = (kbps * 7 ~/ 10).clamp(300, most);
        _changed = ms;
      }
    } else if (took > 180) {
      _good = ms;
    } else if (ms - _good > 2500 && ms - _changed > 1500 && kbps < most) {
      kbps = (kbps * 5 ~/ 4).clamp(300, most);
      _changed = ms;
    }
    return kbps != was;
  }

  void reset() => _sent.clear();
}
