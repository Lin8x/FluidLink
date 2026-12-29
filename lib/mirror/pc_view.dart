import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/client.dart';
import '../core/engine.dart';
import '../core/pc_input.dart';

/// Shows the computer's video on this phone (ScreenPlayer.kt: Android's own VP9 decoder drawing
/// into a Flutter texture).
class PcPlayer {
  static const _ch = MethodChannel('fluidlink/player');

  /// Called when the decoder started over and needs a full picture.
  void Function()? onReset;
  int? texture;

  Future<int?> open(int w, int h) async {
    _ch.setMethodCallHandler((c) async {
      if (c.method == 'reset') onReset?.call();
    });
    return texture = await _ch.invokeMethod<int>('open', {'w': w, 'h': h});
  }

  Future<void> frame(Uint8List data, bool full) => _ch.invokeMethod<void>('frame', {'data': data, 'full': full});
  Future<void> close() async {
    texture = null;
    await _ch.invokeMethod<void>('close');
  }
}

/// X11 key symbols for keys that aren't text.
abstract final class PcKeys {
  static const backspace = 0xff08, tab = 0xff09, enter = 0xff0d, esc = 0xff1b, delete = 0xffff;
  static const left = 0xff51, up = 0xff52, right = 0xff53, down = 0xff54;
  static const shift = 0xffe1, ctrl = 0xffe3, alt = 0xffe9, win = 0xffeb;
}

/// A linked computer's screen, seen and used from here. The computer decides what is allowed.
class PcView extends ChangeNotifier {
  final Future<PeerClient> Function() connect;
  final PcPlayer player;
  final (int, int, int) quality; // longest side, bits a second, frames a second
  PcView({required this.connect, PcPlayer? player, this.quality = (1920, 8000000, 30)}) : player = player ?? PcPlayer() {
    this.player.onReset = () => send(const PcRefresh());
  }

  PcView.to(PeerConn c, {(int, int, int) quality = (1920, 8000000, 30)})
    : this(
        connect: () async {
          final cl = c.client;
          if (cl == null || !c.online) throw PeerError('${c.peer.name} is offline');
          return cl;
        },
        quality: quality,
      );

  /// waiting | live | ended
  String status = 'waiting';

  /// The computer's desktop asks its own question now.
  bool desktopAsks = false;
  bool control = false;

  /// The connection broke and is being made again.
  bool broken = false;

  /// Why it ended, in words, and the computer's answer code.
  String? why;
  int? code;
  int w = 0, h = 0, screen = 0, screens = 1;

  /// The pointer, 0..1 across the computer's screen.
  Offset pointer = const Offset(.5, .5);
  final Set<int> held = {}; // Ctrl, Alt and Win that stay down for the next key
  int frames = 0;

  HttpClientRequest? _input;
  StreamSubscription<List<int>>? _sub;
  bool _over = false, _paused = false;
  int _try = 0;

  Future<void> start() async {
    try {
      await _open(false);
    } catch (e) {
      _end(e is PeerError ? e.message : 'The connection to the computer broke', e is PeerError ? e.status : null);
    }
  }

  Future<void> _open(bool resume) async {
    final n = ++_try;
    final cl = await connect();
    final rs = await cl.watch('/v1/pc/video', {'size': '${quality.$1}', 'rate': '${quality.$2}', 'fps': '${quality.$3}', if (resume) 'resume': '1'});
    if (_over || _paused || n != _try) {
      unawaited(rs.listen(null).cancel());
      return;
    }
    final read = PcPacketReader();
    var work = Future<void>.value();
    _sub = rs.listen(
      (d) {
        try {
          for (final p in read.add(d)) {
            work = work.then((_) => n == _try && !_over ? _packet(p) : null).catchError((Object e) => debugPrint('pc view: $e'));
          }
        } on FormatException {
          _end('Update FluidLink on both devices', null);
        }
      },
      // The computer ends it with a message (see onPc); without one the connection is gone.
      onDone: () => _broke(n),
      onError: (Object _) => _broke(n),
      cancelOnError: true,
    );
    final rq = await cl.feed('/v1/pc/input');
    if (_over || n != _try) {
      rq.abort();
      return;
    }
    _input = rq;
    unawaited(rq.done.then((r) => r.drain<void>()).catchError((_) {}));
    control = (await cl.get('/v1/pc') as Map)['control'] == true;
    broken = false;
    notifyListeners();
  }

  void _broke(int n) {
    if (_over || _paused || n != _try) return;
    // A stop on the computer arrives as an event at about the same moment.
    Timer(const Duration(milliseconds: 400), () {
      if (!_over && !_paused && n == _try) unawaited(_again());
    });
  }

  Future<void> _again() async {
    _drop();
    broken = true;
    notifyListeners();
    final until = DateTime.now().add(const Duration(seconds: 25));
    while (!_over && !_paused && DateTime.now().isBefore(until)) {
      try {
        return await _open(true);
      } on PeerError catch (e) {
        if (e.status != null) return _end(e.message, e.status);
      } catch (_) {}
      await Future.delayed(const Duration(seconds: 1));
    }
    if (!_paused) _end('The connection to the computer broke', null);
  }

  Future<void> _packet(PcPacket p) async {
    if (p.kind == 1) {
      final i = p.info;
      final nw = (i['w'] as num).toInt(), nh = (i['h'] as num).toInt();
      if (nw != w || nh != h || player.texture == null) await player.open(nw, nh);
      w = nw;
      h = nh;
      screen = (i['screen'] as num?)?.toInt() ?? 0;
      screens = (i['screens'] as num?)?.toInt() ?? 1;
      status = 'live';
      desktopAsks = false;
      notifyListeners();
      return;
    }
    await player.frame(p.data, p.full);
    frames++;
    if (frames == 1) notifyListeners();
    // The upload may open a moment after the first frames.
    for (var i = 0; _input == null && i < 50 && !_over; i++) {
      await Future.delayed(const Duration(milliseconds: 20));
    }
    send(PcAck(p.seq));
  }

  /// The computer said something changed (Engine.onPcScreen).
  void onPc(Map e) {
    if (e['step'] == 'desktop') desktopAsks = true;
    if (e['control'] is bool) control = e['control'] as bool;
    if (e['live'] == false) return _end('${e['why'] ?? 'Stopped on the computer'}', null);
    if (!control) held.clear();
    notifyListeners();
  }

  /// The app went to the background, or came back.
  void pause(bool on) {
    if (_over || status != 'live' || on == _paused) return;
    _paused = on;
    if (on) {
      _try++;
      _drop();
    } else {
      unawaited(_again());
    }
  }

  void _drop() {
    unawaited(_sub?.cancel());
    _sub = null;
    final i = _input;
    _input = null;
    i?.abort();
  }

  void _end(String? reason, int? status) {
    if (_over) return;
    _over = true;
    why = reason;
    code = status;
    this.status = 'ended';
    _try++;
    _drop();
    unawaited(player.close().catchError((_) {}));
    notifyListeners();
  }

  Future<void> stop() async {
    if (_over) return;
    _end(null, null);
    try {
      await (await connect()).post('/v1/pc/stop', null, timeout: const Duration(seconds: 5));
    } catch (_) {}
  }

  // ------------------------------------------------------------------ input

  void send(PcInput m) {
    if (_over || (m.controls && !control)) return;
    try {
      _input?.add(m.encode());
    } catch (_) {}
  }

  void moveTo(Offset p) {
    pointer = Offset(p.dx.clamp(0.0, 1.0), p.dy.clamp(0.0, 1.0));
    send(PcMove((pointer.dx * 65535).round(), (pointer.dy * 65535).round()));
    notifyListeners();
  }

  /// The trackpad: [d] in the phone's own points. Quick strokes go further than slow ones.
  void nudge(Offset d) {
    if (w == 0) return;
    final k = 1.2 + min(2.8, d.distance / 6);
    moveTo(pointer + Offset(d.dx * k / w, d.dy * k / h));
  }

  void press(int button, bool down) => send(PcButton(button, down));
  void click([int button = PcButton.left]) {
    press(button, true);
    press(button, false);
  }

  double _sx = 0, _sy = 0;

  /// Two fingers: the page follows them.
  void scroll(Offset d) {
    _sx += d.dx * 4;
    _sy += d.dy * 4;
    final x = _sx.truncate(), y = _sy.truncate();
    if (x == 0 && y == 0) return;
    _sx -= x;
    _sy -= y;
    send(PcWheel(x, y));
  }

  /// Ctrl, Alt or Win: stays down for the next key.
  void hold(int sym) {
    held.contains(sym) ? held.remove(sym) : held.add(sym);
    notifyListeners();
  }

  void key(int sym) {
    final h = held.toList();
    for (final k in h) {
      send(PcKey(k, true));
    }
    send(PcKey(sym, true));
    send(PcKey(sym, false));
    for (final k in h.reversed) {
      send(PcKey(k, false));
    }
    if (h.isNotEmpty) {
      held.clear();
      notifyListeners();
    }
  }

  void type(String t) {
    if (t.isEmpty) return;
    if (held.isNotEmpty) {
      // Ctrl and a letter is a shortcut, not text.
      final r = t.toLowerCase().runes.first;
      key(r < 0x100 ? r : 0x01000000 | r);
      final rest = String.fromCharCodes(t.runes.skip(1));
      if (rest.isNotEmpty) send(PcText(rest));
      return;
    }
    send(PcText(t));
  }

  void pick(int i) => send(PcPickScreen(i));
}

/// What changed in the hidden text field the phone's keyboard types into: characters to delete,
/// then text to type.
(int, String) typedChange(String before, String after) {
  final a = before.runes.toList(), b = after.runes.toList();
  var i = 0;
  while (i < a.length && i < b.length && a[i] == b[i]) {
    i++;
  }
  return (a.length - i, String.fromCharCodes(b.skip(i)));
}
