import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'host.dart';
import 'native.dart';
import 'server.dart';

/// The phone's side of screen sharing without developer options. Android asks the person
/// before every share; then the picture (H.264) goes to the one linked device that asked, and
/// what that device clicks and types comes back. The Android part (ScreenService.kt,
/// ControlService.kt) talks to this over a socket in the app's private folder.
class ScreenHost extends ChangeNotifier {
  final Host host;
  ScreenHost(this.host);

  /// The linked device the screen is, or is about to be, shared with.
  String? peer;
  bool sharing = false;

  /// "FluidLink control" is switched on in Android's accessibility settings.
  bool control = false;
  Completer<void>? _answer;
  Socket? _native;

  /// For tests: stands in for Android.
  @visibleForTesting
  Future<Object?> Function(String method, Map<String, Object?> args)? fake;

  Future<Object?> _call(String m, [Map<String, Object?> a = const {}]) => fake != null ? fake!(m, a) : Native.call<Object>(m, a);

  Future<void> refresh() async {
    final m = await _call('screenState');
    if (m is Map) onNative(m);
  }

  void onNative(Map e) {
    final was = sharing, had = control;
    sharing = e['sharing'] == true;
    control = e['control'] == true;
    final a = _answer;
    if (a != null && !a.isCompleted) {
      if (sharing) a.complete();
      if (!sharing && e['reason'] == 'declined') a.completeError(HttpError(403, 'The phone said no'));
    }
    if (peer != null && (was != sharing || had != control)) {
      host.events.add('screen', {'for': peer, 'sharing': sharing, 'control': controls(peer!), 'reason': '${e['reason'] ?? ''}'});
    }
    if (was && !sharing) {
      _close();
      peer = null;
    }
    notifyListeners();
  }

  /// [id] may also tap and type: the switch for that device, and Android's own.
  bool controls(String id) => control && (host.store.peers[id]?.perms.control ?? false);

  /// The switches for this device changed on this phone.
  void permsChanged(String id) {
    if (peer != id) return;
    if (!(host.store.peers[id]?.perms.screen ?? false)) {
      unawaited(stop().catchError((_) {}));
    } else if (sharing) {
      host.events.add('screen', {'for': id, 'sharing': true, 'control': controls(id), 'reason': ''});
    }
    notifyListeners();
  }

  void _close() {
    _native?.destroy();
    _native = null;
  }

  Future<void> _ask(String id, Map<String, String> q, {bool direct = false}) async {
    final old = _answer;
    if (old != null && !old.isCompleted) old.completeError(HttpError(409, 'Asked again'));
    final a = _answer = Completer<void>();
    a.future.ignore();
    peer = id;
    notifyListeners();
    await _call('screenAsk', {
      'name': host.store.peers[id]?.name ?? 'your computer',
      'size': int.tryParse(q['size'] ?? '') ?? 1920,
      'rate': int.tryParse(q['rate'] ?? '') ?? 8000000,
      'fps': int.tryParse(q['fps'] ?? '') ?? 60,
      'awake': q['awake'] != '0',
      'direct': direct,
    });
    try {
      await a.future.timeout(const Duration(seconds: 90));
    } on TimeoutException {
      await _call('screenStop');
      if (identical(_answer, a)) peer = null;
      throw HttpError(408, 'Nobody answered on the phone');
    } on HttpError {
      if (identical(_answer, a)) peer = null;
      rethrow;
    } finally {
      notifyListeners();
    }
  }

  /// "Share my screen" pressed here on the phone.
  Future<void> offer(String id) async {
    if (sharing) return;
    await _ask(id, const {}, direct: true);
    host.events.add('screenOffer', {'for': id});
  }

  Future<void> stop() async {
    final a = _answer;
    if (a != null && !a.isCompleted) a.completeError(HttpError(409, 'Cancelled'));
    await _call('screenStop');
  }

  /// This device may not see the screen any more (unlinked).
  void forget(String id) {
    if (peer == id) unawaited(stop().catchError((_) {}));
  }

  Stream<List<int>> _video(Socket s) async* {
    try {
      yield* s;
    } finally {
      s.destroy();
      if (identical(_native, s)) _native = null;
    }
  }

  void mount(Server s) {
    void mine(Req r) {
      if (!sharing || peer != host.peerOf(r)) throw HttpError(403, 'The screen isn’t shared with you');
    }

    s.route('GET', '/v1/screen/video', (r) async {
      if (!Platform.isAndroid && fake == null) throw HttpError(404, 'Only phones and tablets share their screen for now');
      final id = host.peerOf(r);
      if (!(host.store.peers[id]?.perms.screen ?? false)) throw HttpError(403, 'The phone doesn’t show its screen to you. Turn it on in FluidLink there.');
      await refresh();
      if (peer != null && peer != id && (sharing || _answer?.isCompleted == false)) throw HttpError(409, 'The phone is sharing its screen with another device');
      if (!sharing) {
        if (r.q['resume'] == '1') throw HttpError(410, 'Screen sharing stopped');
        await _ask(id, r.q);
      }
      mine(r);
      _close(); // the same computer again, after its connection broke
      final path = '${await _call('screenSocket')}';
      final f = File(path);
      if (f.existsSync()) f.deleteSync();
      final srv = await ServerSocket.bind(InternetAddress(path, type: InternetAddressType.unix), 0);
      try {
        final got = srv.first.timeout(const Duration(seconds: 5));
        got.ignore();
        await _call('screenAttach');
        final sock = _native = await got;
        sock.done.ignore();
        return StreamRes(_video(sock), type: 'video/h264', live: true);
      } on TimeoutException {
        throw HttpError(500, 'The phone couldn’t capture its screen');
      } finally {
        await srv.close();
        if (f.existsSync()) f.deleteSync();
      }
    });
    s.route('POST', '/v1/screen/input', (r) async {
      mine(r);
      final sock = _native;
      await for (final b in r.raw) {
        // Only for the share this began with, and only while it lasts.
        if (!sharing || sock == null || !identical(sock, _native)) break;
        if (controls(peer!)) sock.add(b);
      }
      return const JsonRes({'ok': true});
    });
    s.route('GET', '/v1/screen', (r) async {
      await refresh();
      return JsonRes({'sharing': sharing && peer == host.peerOf(r), 'control': controls(host.peerOf(r)), 'see': host.store.peers[host.peerOf(r)]?.perms.screen ?? false});
    });
    s.route('POST', '/v1/screen/stop', (r) async {
      if (peer == host.peerOf(r)) await stop();
      return const JsonRes({'ok': true});
    });
    s.route('POST', '/v1/screen/control', (r) async {
      mine(r);
      if (!(host.store.peers[host.peerOf(r)]?.perms.control ?? false)) throw HttpError(403, 'Control is off for this computer. Turn it on in FluidLink on the phone.');
      await _call('controlAsk');
      return const JsonRes({'ok': true});
    });
    s.route('POST', '/v1/screen/copy', (r) async {
      mine(r);
      if (!controls(host.peerOf(r))) throw HttpError(403, 'Control is off on the phone');
      return JsonRes({
        'text': await _call('screenCopy', {'cut': (await r.json())['cut'] == true}),
      });
    });
  }
}
