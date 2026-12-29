import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fluidlink/core/client.dart';
import 'package:fluidlink/core/clip.dart';
import 'package:fluidlink/core/engine.dart';
import 'package:fluidlink/core/store.dart';
import 'package:fluidlink/mirror/phone_share.dart';
import 'package:path/path.dart' as p;

/// Two FluidLink devices on this machine, talking over real HTTPS.
void main() {
  late Directory tmp;
  late Engine a, b;

  Future<Engine> make(String name, int port) async {
    final e = Engine();
    await e.init(stateDir: p.join(tmp.path, name, 'state'), firstPort: port);
    e.host.root = p.join(tmp.path, name, 'files');
    await Directory(e.host.root).create(recursive: true);
    return e;
  }

  Future<void> waitFor(bool Function() ok, {Duration within = const Duration(seconds: 15)}) async {
    final end = DateTime.now().add(within);
    while (!ok()) {
      if (DateTime.now().isAfter(end)) throw TimeoutException('waited too long');
      await Future.delayed(const Duration(milliseconds: 50));
    }
  }

  Future<PairAttempt> link({bool yes = true, String? code}) async {
    void approve() {
      final pp = b.pairPrompt;
      if (pp != null && !pp.answer.isCompleted) pp.answer.complete(yes);
    }

    b.addListener(approve);
    final at = a.pair(host: '127.0.0.1', port: b.port, code: code);
    await waitFor(() => at.status == 'approved' || at.status == 'declined' || at.status == 'failed');
    b.removeListener(approve);
    return at;
  }

  // flutter_test_config.dart starts the widget test binding, which fakes every HTTP
  // request; these tests talk over real HTTPS.
  setUpAll(() => HttpOverrides.global = null);

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('fluidlink-test');
    a = await make('a', 18830);
    b = await make('b', 18840);
  });

  tearDown(() async {
    a.dispose();
    b.dispose();
    await Future.delayed(const Duration(milliseconds: 300)); // saves still in flight
    await tmp.delete(recursive: true);
  });

  test('match codes agree and linking needs a yes', () async {
    final no = await link(yes: false);
    expect(no.status, 'declined');
    expect(a.store.peers, isEmpty);
    expect(b.store.peers, isEmpty);

    final at = await link();
    expect(at.status, 'approved');
    expect(at.code, matches(RegExp(r'^\d{3} \d{3}$')));
    expect(a.store.peers.keys, contains(b.me.id));
    expect(b.store.peers.keys, contains(a.me.id));
    // Both pinned the other's real certificate.
    expect(a.store.peers[b.me.id]!.fingerprint, b.me.fingerprint);
    expect(b.store.peers[a.me.id]!.fingerprint, a.me.fingerprint);
  });

  test('linking the same device again keeps its name and settings, without a second entry', () async {
    await link();
    final p1 = a.store.peers[b.me.id]!;
    await a.rename(p1, 'My phone');
    p1.perms.messages = false;
    p1.clipMode = 'auto';
    expect((await link()).status, 'approved');
    final p2 = a.store.peers.values.single;
    expect(p2.secret, isNot(p1.secret));
    expect([p2.name, p2.perms.messages, p2.perms.photos, p2.clipMode], ['My phone', false, true, 'auto']);
  });

  group('a device that looks like an old one', () {
    late Peer fresh, old;
    setUp(() async {
      await link();
      fresh = a.store.peers[b.me.id]!;
      await waitFor(() => a.conns[b.me.id]!.online);
      old = Peer(id: 'old', name: 'Kitchen tablet', kind: fresh.kind, os: fresh.os, fingerprint: 'ab12' * 16, secret: 'oldsecret', ownName: fresh.ownName, model: fresh.model, clipMode: 'auto');
      old.perms
        ..files = false
        ..mutedApps = {'com.example.app'};
      a.store.peers['old'] = old;
      a.settings
        ..selectedPeer = 'old'
        ..pinnedApps = ['old/com.example.notes', 'x/y'];
    });

    test('is only asked about, and "yes" makes them one and stops the old key', () async {
      expect(a.lookalike(fresh), old);
      expect(a.store.peers, hasLength(2), reason: 'nothing happens before the answer');
      fresh.perms.tools = false;
      final secret = fresh.secret, fp = fresh.fingerprint;
      await a.joinSame(fresh, old);
      expect(a.store.peers.keys, [b.me.id]);
      expect([fresh.name, fresh.clipMode, fresh.secret, fresh.fingerprint], ['Kitchen tablet', 'auto', secret, fp]);
      expect([fresh.perms.files, fresh.perms.tools, fresh.perms.photos], [false, false, true], reason: 'never wider than either');
      expect(fresh.perms.mutedApps, {'com.example.app'});
      expect(a.settings.selectedPeer, b.me.id);
      expect(a.settings.pinnedApps, ['${b.me.id}/com.example.notes', 'x/y']);
      final c = PeerClient(host: '127.0.0.1', port: a.port, expectFingerprint: a.me.fingerprint, selfId: 'old', secret: 'oldsecret');
      await expectLater(c.get('/v1/status'), throwsA(isA<PeerError>().having((e) => e.status, 'status', 401)));
      c.close();
      expect(a.conns[b.me.id]!.online, isTrue, reason: 'the new link goes on');
    });

    test('"no" keeps both and is remembered', () async {
      await a.keepBoth(fresh, old);
      expect(a.lookalike(fresh), isNull);
      expect(a.store.peers, hasLength(2));
      expect(Peer.fromJson(fresh.toJson()).notSame, {'old'});
    });

    test('no question for another model, another kind, or before it proved its key', () async {
      fresh.model = 'Model one';
      old.model = 'Model two';
      expect(a.lookalike(fresh), isNull);
      old.model = fresh.model;
      old.kind = 'tv';
      expect(a.lookalike(fresh), isNull);
      old.kind = fresh.kind;
      expect(a.lookalike(fresh), old);
      a.conns[b.me.id]!.online = false;
      expect(a.lookalike(fresh), isNull);
    });
  });

  test('pair code is the same on both sides and changes with the nonce', () {
    expect(pairCode('fa', 'fb', 'n1', 'n2'), pairCode('fb', 'fa', 'n2', 'n1'));
    expect(pairCode('fa', 'fb', 'n1', 'n2') == pairCode('fa', 'fb', 'n1', 'n3'), isFalse);
  });

  test('a linked device browses, writes, renames and deletes files with undo', () async {
    await link();
    final c = a.conns[b.me.id]!;
    await waitFor(() => c.online);
    await File(p.join(b.host.root, 'Notes.txt')).writeAsString('hello');
    await Directory(p.join(b.host.root, 'Docs')).create();

    final list = await c.get('/v1/fs/list', {'path': ''}) as Map;
    expect([for (final i in list['items']) i['name']], ['Docs', 'Notes.txt']);

    final local = File(p.join(tmp.path, 'up.txt'))..writeAsStringSync('from a');
    final at = await c.upload(local.path, 'Docs/up.txt');
    expect(at, 'Docs/up.txt');
    expect(File(p.join(b.host.root, 'Docs', 'up.txt')).readAsStringSync(), 'from a');
    // Same name again: kept both.
    expect(await c.upload(local.path, 'Docs/up.txt'), 'Docs/up (2).txt');

    final got = await c.download('/v1/fs/read', {'path': 'Notes.txt'}, p.join(tmp.path, 'down', 'Notes.txt'));
    expect(File(got).readAsStringSync(), 'hello');

    await c.post('/v1/fs/op', {'op': 'rename', 'path': 'Notes.txt', 'name': 'Packing.txt'});
    expect(File(p.join(b.host.root, 'Packing.txt')).existsSync(), isTrue);

    final del = await c.post('/v1/fs/op', {
      'op': 'delete',
      'paths': ['Packing.txt'],
    }) as Map;
    expect(File(p.join(b.host.root, 'Packing.txt')).existsSync(), isFalse);
    await c.post('/v1/fs/op', {'op': 'restore', 'trashed': del['trashed']});
    expect(File(p.join(b.host.root, 'Packing.txt')).readAsStringSync(), 'hello');
  });

  test('paths outside the shared folder are refused', () async {
    await link();
    final c = a.conns[b.me.id]!;
    await waitFor(() => c.online);
    await expectLater(c.get('/v1/fs/list', {'path': '../..'}), throwsA(isA<PeerError>().having((e) => e.status, 'status', 403)));
  });

  test('permissions turned off on the device are enforced', () async {
    await link();
    final c = a.conns[b.me.id]!;
    await waitFor(() => c.online);
    b.store.peers[a.me.id]!.perms.files = false;
    await expectLater(c.get('/v1/fs/list', {'path': ''}), throwsA(isA<PeerError>().having((e) => e.status, 'status', 403)));
  });

  test('stopping the ringing on the device tells the one that rang it, and only that one', () async {
    await link();
    final c = a.conns[b.me.id]!;
    await waitFor(() => c.online);
    b.host.mute = true;
    final got = <Map>[];
    final sub = c.changes.where((e) => e['type'] == 'ring').listen(got.add);
    final r = await c.post('/v1/ring', {'on': true}) as Map;
    expect(r['ringing'], isTrue);
    expect(r['notice'], isTrue);
    b.host.ringStopped();
    await waitFor(() => got.isNotEmpty);
    expect(got.single['on'], isFalse);
    expect(got.single['for'], a.me.id);
    b.host.ringStopped(); // already quiet
    // Stopped from here: nothing to tell.
    await c.post('/v1/ring', {'on': true});
    expect((await c.post('/v1/ring', {'on': false}) as Map)['ringing'], isFalse);
    b.host.ringStopped();
    await Future.delayed(const Duration(milliseconds: 300));
    expect(got, hasLength(1));
    await sub.cancel();
  });

  test('an unlinked or wrong key is refused, and unlinking cuts it off', () async {
    await link();
    final c = a.conns[b.me.id]!;
    await waitFor(() => c.online);
    final bad = PeerClient(host: '127.0.0.1', port: b.port, expectFingerprint: b.me.fingerprint, selfId: a.me.id, secret: 'wrong');
    await expectLater(bad.get('/v1/status'), throwsA(isA<PeerError>().having((e) => e.status, 'status', 401)));
    bad.close();

    await a.unlink(a.store.peers[b.me.id]!);
    expect(b.store.peers, isEmpty);
    final old = PeerClient(host: '127.0.0.1', port: b.port, expectFingerprint: b.me.fingerprint, selfId: a.me.id, secret: 'x');
    await expectLater(old.get('/v1/status'), throwsA(isA<PeerError>()));
    old.close();
  });

  test('a changed certificate is refused', () async {
    await link();
    final peer = a.store.peers[b.me.id]!;
    final c = PeerClient(host: '127.0.0.1', port: b.port, expectFingerprint: 'not-the-real-one', selfId: a.me.id, secret: peer.secret);
    await expectLater(c.get('/v1/status'), throwsA(anything));
    c.close();
  });

  test('automatic clipboard sync follows each side\'s mode, and doesn\'t bounce back', () async {
    await link();
    final ab = a.conns[b.me.id]!, ba = b.conns[a.me.id]!;
    await waitFor(() => ab.online && ba.online);
    final atA = <String>[], atB = <String>[];
    a.onClip = (_, i) => atA.add(i.text ?? '');
    b.onClip = (_, i) => atB.add(i.text ?? '');
    b.host.onRemoteClip = (from, item, {required auto}) => b.remoteClip(from, item, auto: auto);
    a.host.onRemoteClip = (from, item, {required auto}) => a.remoteClip(from, item, auto: auto);

    // Both off (the default): nothing moves on its own.
    b.localClip(ClipItem(text: 'one'));
    await Future.delayed(const Duration(milliseconds: 400));
    expect(atA, isEmpty);

    // b sends, a only receives: b's copies arrive at a.
    await b.setClipMode(b.store.peers[a.me.id]!, ClipMode.send);
    await a.setClipMode(a.store.peers[b.me.id]!, ClipMode.receive);
    b.localClip(ClipItem(text: 'two'));
    await waitFor(() => atA.contains('two'));

    // a's own copies don't go to b (a doesn't send), and the copy that just arrived isn't sent back.
    a.localClip(ClipItem(text: 'two'));
    a.localClip(ClipItem(text: 'three'));
    await Future.delayed(const Duration(milliseconds: 400));
    expect(atB, isEmpty);

    // A secret copy never leaves.
    b.localClip(ClipItem(text: 'hunter2'), secret: true);
    await Future.delayed(const Duration(milliseconds: 400));
    expect(atA, isNot(contains('hunter2')));

    // "Send clipboard to …" works whatever the mode.
    await a.sendClip(ab, ClipItem(text: 'on purpose'));
    await waitFor(() => atB.contains('on purpose'));
  });

  test('the global switch stops automatic copies', () async {
    await link();
    final ab = a.conns[b.me.id]!, ba = b.conns[a.me.id]!;
    await waitFor(() => ab.online && ba.online);
    final atA = <String>[];
    a.onClip = (_, i) => atA.add(i.text ?? '');
    a.host.onRemoteClip = (from, item, {required auto}) => a.remoteClip(from, item, auto: auto);
    await b.setClipMode(b.store.peers[a.me.id]!, ClipMode.auto);
    await a.setClipMode(a.store.peers[b.me.id]!, ClipMode.auto);
    a.settings.shareClipboard = false;
    b.localClip(ClipItem(text: 'blocked'));
    await Future.delayed(const Duration(milliseconds: 400));
    expect(atA, isEmpty);
  });

  test('linking turned off still accepts a valid one-time code, once', () async {
    await b.setDiscoverable(false);
    final refused = await link();
    expect(refused.status, 'failed');
    final inv = b.newInvite();
    final ok = await link(code: inv.code);
    expect(ok.status, 'approved');
    expect(b.invite, isNull);
  });

  group('screen sharing without developer options', () {
    final calls = <String>[];
    final typed = <int>[];
    Socket? phone;

    /// Stands in for Android: [answer] is what the person does with the prompt.
    void android(Engine e, {bool answer = true, bool control = true}) {
      final sock = p.join(tmp.path, 's.sock');
      var sharing = false;
      Map state([String why = '']) => {'type': 'screen', 'sharing': sharing, 'control': control, 'reason': why};
      e.host.screen.fake = (m, a) async {
        calls.add(m);
        switch (m) {
          case 'screenState':
            return state();
          case 'screenSocket':
            return sock;
          case 'screenAsk':
            sharing = answer;
            Timer(const Duration(milliseconds: 50), () => e.host.screen.onNative(state(answer ? '' : 'declined')));
          case 'screenAttach':
            final s = phone = await Socket.connect(InternetAddress(sock, type: InternetAddressType.unix), 0);
            s.listen(typed.addAll, onError: (_) {});
            s.add([0, 0, 0, 1, 0x67, 7]);
          case 'screenStop':
            sharing = false;
            phone?.destroy();
            e.host.screen.onNative(state('stopped'));
        }
        return null;
      };
    }

    setUp(() {
      calls.clear();
      typed.clear();
    });

    Future<PeerConn> linked() async {
      final at = await link();
      final c = a.conns[at.peer!.id]!;
      c.poke();
      await waitFor(() => c.online);
      return c;
    }

    test('the picture comes, clicks go back, and Stop ends it on the phone', () async {
      final c = await linked();
      android(b);
      final s = PhoneShare.to(c);
      await s.start();
      expect(s.status, 'live');
      expect(s.waiting, isFalse);
      await waitFor(() => s.bytesIn >= 6);
      expect(s.control, isTrue);
      s.videoW = 100;
      s.videoH = 200;
      s.touch(0, 50, 100);
      await waitFor(() => typed.length >= 32);
      expect(typed.take(2), [2, 0]);
      await s.stop();
      await waitFor(() => !b.host.screen.sharing);
      expect(b.host.screen.peer, isNull);
    }, skip: Platform.isWindows);

    test('a broken connection comes back without asking again', () async {
      final c = await linked();
      android(b);
      final s = PhoneShare.to(c);
      await s.start();
      await waitFor(() => s.bytesIn >= 6);
      c.drop();
      c.poke();
      await waitFor(() => s.bytesIn >= 12);
      expect(s.status, 'live');
      expect(calls.where((m) => m == 'screenAsk'), hasLength(1));
      await s.stop();
    }, skip: Platform.isWindows);

    test('No on the phone, and nobody else gets the picture', () async {
      final c = await linked();
      android(b, answer: false);
      final s = PhoneShare.to(c);
      await s.start();
      expect(s.status, 'ended');
      expect(s.endedWhy, 'The phone said no');
      expect(s.bytesIn, 0);
      await expectLater(c.post('/v1/screen/copy', {}), throwsA(isA<PeerError>()));
    }, skip: Platform.isWindows);

    test('unlinking on the phone ends the share', () async {
      final c = await linked();
      android(b);
      final s = PhoneShare.to(c);
      await s.start();
      expect(b.host.screen.sharing, isTrue);
      await b.unlink(b.store.peers[a.me.id]!);
      await waitFor(() => !b.host.screen.sharing);
      expect(calls, contains('screenStop'));
      await s.stop();
    }, skip: Platform.isWindows);

    test('sharing from the phone tells only that computer', () async {
      final c = await linked();
      android(b);
      final got = Completer<Map>();
      a.onScreen = (_, e) {
        if (e['type'] == 'screenOffer') got.complete(e);
      };
      await b.host.screen.offer(a.me.id);
      expect((await got.future.timeout(const Duration(seconds: 10)))['for'], a.me.id);
      final s = PhoneShare.to(c);
      await s.start();
      expect(s.status, 'live');
      expect(calls.where((m) => m == 'screenAsk'), hasLength(1));
      await s.stop();
    }, skip: Platform.isWindows);
  });
}
