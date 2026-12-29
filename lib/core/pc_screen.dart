import 'dart:async';

import 'package:flutter/foundation.dart';

import 'host.dart';
import 'pc_input.dart';
import 'pc_notice.dart';
import 'screen_lib.dart';
import 'server.dart';
import 'store.dart';

/// The question on this computer: may [peer] use it?
class PcAsk {
  final String peer;
  final answer = Completer<PcAnswer>();
  PcAsk(this.peer);
}

enum PcAnswer { once, always, no, cancelled }

/// This computer's screen, seen and used from one linked phone at a time. Everything is checked
/// here, on the computer it's about: whether that phone may see it, may control it, and whether
/// someone has to allow it first ([Perms.screen], [Perms.control], [Perms.askFirst]).
class PcScreen extends ChangeNotifier {
  final Host host;
  Capture capture;
  final PcNotice notice;
  PcScreen(this.host, {Capture? capture, PcNotice? notice}) : capture = capture ?? ScreenLib(), notice = notice ?? PcNotice();

  /// The phone that uses it, or is about to.
  String? peer;
  bool live = false;

  /// The question to show here.
  PcAsk? ask;

  StreamController<PcPacket>? _out;
  Map _info = const {};
  PcRate? _rate;
  Completer<void>? _ready;
  Timer? _grace, _watch;
  final _clock = Stopwatch()..start();
  int _run = 0;

  /// How long a phone that lost its connection can come back without a new question.
  static const grace = Duration(seconds: 30);

  bool get available => capture.available;
  Perms? _perms(String id) => host.store.peers[id]?.perms;
  bool _controls(String id) => _perms(id)?.control ?? false;

  /// While a phone is connected its access can only be taken away here: a phone that controls
  /// this computer could otherwise give itself more.
  bool get frozen => peer != null;

  void _tell(String id, Map<String, Object?> e) => host.events.add('pcScreen', {'for': id, ...e});

  Future<Map> state(String id) async => {
    'see': _perms(id)?.screen ?? false,
    'control': _controls(id),
    'ask': _perms(id)?.askFirst ?? true,
    'locked': await capture.locked(),
    'live': live && peer == id,
  };

  /// The switches for this device changed here.
  void permsChanged(String id) {
    if (peer == id && !(_perms(id)?.screen ?? false)) end('off');
    if (peer == id && live) unawaited(notice.show(_name(id), control: _controls(id), onStop: () => end('stopped')));
    _tell(id, {'see': _perms(id)?.screen ?? false, 'control': _controls(id), 'ask': _perms(id)?.askFirst ?? true});
    notifyListeners();
  }

  /// Not linked anymore.
  void forget(String id) {
    if (peer == id) end('off');
  }

  String _name(String id) => host.store.peers[id]?.name ?? 'A linked phone';

  /// Ends it, whatever state it's in. [why]: stopped (here), left (by the phone), off, locked, or
  /// words for the person.
  void end(String why) {
    final id = peer;
    if (id == null) return;
    _run++;
    peer = null;
    final was = live;
    live = false;
    _grace?.cancel();
    _watch?.cancel();
    final a = ask;
    ask = null;
    if (a != null && !a.answer.isCompleted) a.answer.complete(PcAnswer.cancelled);
    final r = _ready;
    _ready = null;
    if (r != null && !r.isCompleted) r.completeError(HttpError(409, _words(why)));
    capture.stop();
    final o = _out;
    _out = null;
    unawaited(o?.close());
    unawaited(notice.hide());
    if (was && why != 'left') _tell(id, {'live': false, 'why': _words(why)});
    notifyListeners();
  }

  String _words(String why) => switch (why) {
    'stopped' || '' => 'Stopped on the computer',
    'left' => 'Cancelled',
    'off' => 'Turned off on the computer',
    'locked' => 'The computer locked',
    _ => why,
  };

  Future<void> _begin(String id, Map<String, String> q) async {
    final run = ++_run;
    void still() {
      if (run != _run) throw HttpError(409, 'Cancelled');
    }

    peer = id;
    notifyListeners();
    try {
      final perms = _perms(id)!;
      if (perms.askFirst) {
        final a = ask = PcAsk(id);
        notifyListeners();
        final yes = await a.answer.future.timeout(const Duration(seconds: 90), onTimeout: () => PcAnswer.cancelled);
        still();
        ask = null;
        notifyListeners();
        if (yes == PcAnswer.no) throw HttpError(403, 'The computer said no');
        if (yes == PcAnswer.cancelled) throw HttpError(408, 'Nobody answered on the computer');
        if (yes == PcAnswer.always) {
          perms.askFirst = false;
          await host.store.savePeers();
          still();
        }
      }
      if (capture.asks) _tell(id, {'step': 'desktop'});
      final kbps = ((int.tryParse(q['rate'] ?? '') ?? 8000000) ~/ 1000).clamp(300, 40000);
      _rate = PcRate(kbps);
      _info = const {};
      final ready = _ready = Completer<void>();
      ready.future.ignore();
      _out = StreamController<PcPacket>();
      capture.start(
        size: (int.tryParse(q['size'] ?? '') ?? 1920).clamp(480, 3840),
        kbps: kbps,
        fps: (int.tryParse(q['fps'] ?? '') ?? 30).clamp(5, 60),
        token: host.store.settings.screenToken,
        onPacket: (p) => _packet(run, p),
        onEnd: (why) {
          if (run == _run) end(why);
        },
      );
      await ready.future.timeout(const Duration(minutes: 2), onTimeout: () => throw HttpError(408, 'Nobody answered on the computer'));
      still();
      live = true;
      _watch = Timer.periodic(const Duration(seconds: 2), (_) async {
        if (await capture.locked() && run == _run) end('locked');
      });
      unawaited(notice.show(_name(id), control: _controls(id), onStop: () => end('stopped')));
      notifyListeners();
    } catch (_) {
      if (run == _run) end('left');
      rethrow;
    }
  }

  void _packet(int run, PcPacket p) {
    if (run != _run) return;
    if (p.kind == 1) {
      final i = Map.of(p.info);
      final token = '${i.remove('token') ?? ''}';
      if (capture.asks && token != host.store.settings.screenToken) {
        // The desktop's own "remember this", good for one more time.
        host.store.settings.screenToken = token;
        unawaited(host.store.saveSettings());
      }
      _info = i;
      _out?.add(PcPacket.info(i));
      final r = _ready;
      if (r != null && !r.isCompleted) r.complete();
      return;
    }
    _rate?.sent(p.seq, _clock.elapsedMilliseconds);
    _out?.add(p);
  }

  Stream<List<int>> _send(int run, StreamController<PcPacket> out) async* {
    try {
      await for (final p in out.stream) {
        yield p.encode();
      }
    } finally {
      // The phone went away without saying so: it can come back for a while.
      if (run == _run && identical(out, _out)) {
        _out = null;
        _grace?.cancel();
        _grace = Timer(grace, () => end('left'));
      }
    }
  }

  void mount(Server s) {
    s.route('GET', '/v1/pc', (r) async {
      if (!available) throw HttpError(404, 'This device doesn’t show its screen');
      return JsonRes(await state(host.peerOf(r)));
    });
    s.route('GET', '/v1/pc/video', (r) async {
      if (!available) throw HttpError(404, 'This device doesn’t show its screen');
      final id = host.peerOf(r);
      if (!(_perms(id)?.screen ?? false)) throw HttpError(403, 'This computer doesn’t show its screen to you. Turn it on in FluidLink there.');
      if (peer != null && peer != id) throw HttpError(409, 'Another device is using this computer');
      if (await capture.locked()) throw HttpError(423, 'The computer is locked');
      if (r.q['resume'] == '1') {
        if (!live || peer != id) throw HttpError(410, 'It stopped on the computer');
        _grace?.cancel();
        final old = _out;
        _out = StreamController<PcPacket>()..add(PcPacket.info(_info));
        unawaited(old?.close());
        _rate?.reset();
        capture.restart();
      } else {
        end('left');
        await _begin(id, r.q);
      }
      final out = _out;
      if (out == null) throw HttpError(409, 'Cancelled');
      return StreamRes(_send(_run, out), type: 'application/x-fluidlink-screen', live: true);
    });
    s.route('POST', '/v1/pc/input', (r) async {
      final id = host.peerOf(r), run = _run;
      if (!live || peer != id) throw HttpError(403, 'The screen isn’t shared with you');
      final read = PcInputReader();
      try {
        await for (final b in r.raw) {
          for (final m in read.add(b)) {
            if (run != _run) return const JsonRes({'ok': false});
            _input(id, m);
          }
        }
      } on FormatException {
        throw HttpError(400, 'Not understood');
      }
      return const JsonRes({'ok': true});
    });
    s.route('POST', '/v1/pc/stop', (r) async {
      if (peer == host.peerOf(r)) end('left');
      return const JsonRes({'ok': true});
    });
  }

  void _input(String id, PcInput m) {
    // Asked every time, so switching control off counts from the next key on.
    if (m.controls) {
      if (_controls(id)) capture.input(m);
      return;
    }
    switch (m) {
      case PcAck(:final seq):
        capture.ack(seq);
        final r = _rate;
        if (r != null && r.arrived(seq, _clock.elapsedMilliseconds)) capture.rate(r.kbps);
      case PcPickScreen(:final index):
        capture.screen(index);
      case PcRefresh():
        _rate?.reset();
        capture.restart();
      default:
    }
  }

  @override
  void dispose() {
    end('left');
    super.dispose();
  }
}
