import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../core/client.dart';
import '../core/engine.dart';
import '../core/store.dart';
import 'scrcpy.dart';

/// A phone's screen through FluidLink itself, without adb or developer options: the picture
/// comes over the linked, encrypted connection after the person agrees on the phone, and
/// clicks and keys go back as the same messages scrcpy uses.
class PhoneShare extends MirrorSession {
  /// The connection to the phone now; asked again after it broke.
  final Future<PeerClient> Function() connect;

  /// "FluidLink control" is on, on the phone.
  bool control = false;
  HttpClientRequest? _input;
  bool _over = false;

  /// Why it ended, in words for the person.
  String? endedWhy;

  PhoneShare({required this.connect, super.maxSize, super.bitRate, super.maxFps, super.stayAwake}) : super(serial: '');

  /// For a linked device this FluidLink is connected to.
  PhoneShare.to(PeerConn c, {super.maxSize, super.bitRate, super.maxFps, super.stayAwake})
    : connect = (() async {
        final cl = c.client;
        if (cl == null || !c.online) throw PeerError('${c.peer.name} is offline');
        return cl;
      }),
      super(serial: '');

  @override
  bool get canControl => control;
  @override
  bool get overAdb => false;

  @override
  Future<void> start() async {
    waiting = true;
    notifyListeners();
    try {
      await openPlayer();
      await _watch(false);
    } catch (e) {
      _end(e is PeerError ? e.message : 'The connection to the phone broke');
    }
  }

  Future<void> _watch(bool resume) async {
    final cl = await connect();
    final rs = await cl.watch('/v1/screen/video', {'size': '$maxSize', 'rate': '$bitRate', 'fps': '$maxFps', if (!stayAwake) 'awake': '0', if (resume) 'resume': '1'});
    if (_over) {
      unawaited(rs.listen(null).cancel());
      return;
    }
    waiting = false;
    status = 'live';
    rs.listen((d) => onVideo(d is Uint8List ? d : Uint8List.fromList(d)), onDone: () => _end(null), onError: (Object _) => unawaited(_again()), cancelOnError: true);
    try {
      control = (await cl.get('/v1/screen') as Map)['control'] == true;
      final rq = _input = await cl.feed('/v1/screen/input');
      unawaited(rq.done.then((r) => r.drain<void>()).catchError((_) {}));
    } catch (_) {} // the picture alone still works; the next break tries again
    notifyListeners();
  }

  /// The network hiccuped. The phone keeps the share for 30 seconds, without asking again.
  Future<void> _again() async {
    _dropInput();
    final until = DateTime.now().add(const Duration(seconds: 25));
    while (!_over && DateTime.now().isBefore(until)) {
      try {
        await _watch(true);
        return;
      } on PeerError catch (e) {
        if (e.status != null) return _end(null);
      } catch (_) {}
      await Future.delayed(const Duration(seconds: 1));
    }
    _end('The connection to the phone broke');
  }

  /// The phone said something changed (see Engine.onScreen).
  void onPhone(Map e) {
    control = e['control'] == true;
    if (e['sharing'] == false) {
      if (e['reason'] == 'locked') endedWhy = 'The phone locked, so sharing stopped';
      if (e['reason'] == 'failed') endedWhy = 'The phone couldn’t capture its screen';
    }
    notifyListeners();
  }

  void _dropInput() {
    final i = _input;
    _input = null;
    i?.abort();
  }

  void _end(String? why) {
    if (_over) return;
    _over = true;
    endedWhy ??= why;
    waiting = false;
    status = 'ended';
    _dropInput();
    closePlayer();
    notifyListeners();
  }

  /// Turns control on: the phone shows the way.
  Future<void> askControl() async => (await connect()).post('/v1/screen/control', null);

  /// Leaves without ending the share, so FluidLink's other window can take it over.
  Future<void> leave() async => _end(null);

  @override
  Future<void> stop() async {
    final was = !_over;
    _end(null);
    if (!was) return;
    try {
      await (await connect()).post('/v1/screen/stop', null, timeout: const Duration(seconds: 5));
    } catch (_) {}
  }

  @override
  void send(Uint8List m) {
    if (!control || _over) return;
    try {
      _input?.add(m);
    } catch (_) {}
  }

  @override
  void getClipboard({int copyKey = 1}) => unawaited(_copy(copyKey == 2));

  Future<void> _copy(bool cut) async {
    if (!control) return;
    try {
      final t = (await (await connect()).post('/v1/screen/copy', {'cut': cut}) as Map)['text'];
      if (t is String && t.isNotEmpty) onPhoneClipboard?.call(t);
    } catch (_) {}
  }
}

/// A connection to [peer] for a window of its own, which has no [Engine]: its known addresses
/// on this network or VPN, checked against its pinned certificate.
Future<PeerClient> reachPeer(Store store, Peer peer) async {
  for (final a in peer.addresses.reversed) {
    final cl = PeerClient(host: a, port: peer.port, expectFingerprint: peer.fingerprint, selfId: store.identity.id, secret: peer.secret);
    try {
      await cl.get('/v1/status', timeout: const Duration(seconds: 4));
      return cl;
    } catch (_) {
      cl.close();
    }
  }
  throw PeerError('Can’t reach ${peer.name}. Open FluidLink on both devices, on the same network.');
}
