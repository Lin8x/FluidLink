import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fluidlink/core/client.dart';
import 'package:fluidlink/core/engine.dart';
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

  test('clipboard and events arrive by long polling', () async {
    await link();
    final c = a.conns[b.me.id]!;
    await waitFor(() => c.online);
    final got = Completer<String>();
    a.onClip = (_, t) => got.complete(t);
    await Future.delayed(const Duration(milliseconds: 200));
    b.localClip('copied on b');
    expect(await got.future.timeout(const Duration(seconds: 10)), 'copied on b');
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
}
