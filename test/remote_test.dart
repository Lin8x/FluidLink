import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fluidlink/core/client.dart';
import 'package:fluidlink/core/engine.dart';
import 'package:fluidlink/core/remote.dart';
import 'package:path/path.dart' as p;

/// A tunnel provider that can be hacked: forwards bytes to the gate and records or changes them.
class Tunnel {
  final ServerSocket _s;
  final seen = <int>[];
  bool tamper = false;
  Tunnel._(this._s);
  int get port => _s.port;
  static Future<Tunnel> start(int to) async {
    final t = Tunnel._(await ServerSocket.bind(InternetAddress.loopbackIPv4, 0));
    t._s.listen((a) async {
      try {
        final b = await Socket.connect('127.0.0.1', to);
        void copy(Socket x, Socket y) => x.listen(
          (d) {
            t.seen.addAll(d);
            if (t.tamper && d.length > 200) d[d.length - 5] ^= 1;
            y.add(d);
          },
          onDone: y.destroy,
          onError: (_) => y.destroy(),
        );
        a.done.catchError((_) {});
        b.done.catchError((_) {});
        copy(a, b);
        copy(b, a);
      } catch (_) {
        a.destroy();
      }
    });
    return t;
  }

  Future<void> stop() => _s.close();
}

void main() {
  late Directory tmp;
  late Engine pc, phone;
  late Tunnel tunnel;

  Future<Engine> make(String name, int port, int gate) async {
    final e = Engine()..gatePort = gate;
    await e.init(stateDir: p.join(tmp.path, name, 'state'), firstPort: port);
    e.host.root = p.join(tmp.path, name, 'files');
    await Directory(e.host.root).create(recursive: true);
    return e;
  }

  Future<void> waitFor(bool Function() ok, {int secs = 20}) async {
    final end = DateTime.now().add(Duration(seconds: secs));
    while (!ok()) {
      if (DateTime.now().isAfter(end)) throw TimeoutException('waited too long');
      await Future.delayed(const Duration(milliseconds: 50));
    }
  }

  setUpAll(() {
    HttpOverrides.global = null;
    allowPlainLoopback = true;
  });

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('fluidlink-remote');
    pc = await make('pc', 18930, 18935);
    phone = await make('phone', 18940, 18945);
    // Both run on one machine, so its real network address would always work: keep it out.
    pc.host.addresses = phone.host.addresses = null;
    void yes() => pc.pairPrompt?.answer.isCompleted == false ? pc.pairPrompt!.answer.complete(true) : null;
    pc.addListener(yes);
    final at = phone.pair(host: '127.0.0.1', port: pc.port);
    await waitFor(() => at.status == 'approved');
    await waitFor(() => phone.conns[pc.me.id]!.online);
    await pc.openGate();
    tunnel = await Tunnel.start(pc.gate.port);
  });

  tearDown(() async {
    pc.dispose();
    phone.dispose();
    await tunnel.stop();
    await Future.delayed(const Duration(milliseconds: 300));
    await tmp.delete(recursive: true);
  });

  /// The phone leaves home: the addresses each side knew stop working.
  Future<(PeerConn, PeerConn)> leave() async {
    await pc.setRemote('other', 'http://127.0.0.1:${tunnel.port}');
    final a = phone.conns[pc.me.id]!, b = pc.conns[phone.me.id]!;
    await waitFor(() => a.peer.remote != null);
    for (final c in [a, b]) {
      c.stop();
      c.peer.addresses.clear();
    }
    phone.discovery.stop();
    pc.discovery.stop();
    phone.discovery.devices.clear();
    pc.discovery.devices.clear();
    return (a, b);
  }

  test('the address check reaches this computer, and says what is wrong otherwise', () async {
    expect(await pc.checkAddress('http://127.0.0.1:${tunnel.port}'), isNull);
    expect(await pc.checkAddress('hello'), contains('https://'));
    final web = await HttpServer.bind('127.0.0.1', 0)
      ..listen((r) => r.response.close());
    expect(await pc.checkAddress('http://127.0.0.1:${web.port}'), contains('doesn’t lead to FluidLink'));
    await web.close(force: true);
  });

  test('away from home, both directions work and the tunnel sees nothing readable', () async {
    final (a, b) = await leave();
    tunnel.seen.clear();
    a.start();
    await waitFor(() => a.online);
    expect(a.link, 'Away from home');
    await File(p.join(pc.host.root, 'secret.txt')).writeAsString('the-readable-secret');
    final got = await a.download('/v1/fs/read', {'path': 'secret.txt'}, p.join(tmp.path, 'got.txt'));
    expect(File(got).readAsStringSync(), 'the-readable-secret');

    // The computer reaches the phone back through the phone's own outgoing connection.
    await waitFor(() => pc.gate.reachable(phone.me.id));
    b.start();
    await waitFor(() => b.online);
    expect(b.link, 'Away from home');
    final big = File(p.join(tmp.path, 'big.bin'))..writeAsBytesSync(List.generate(3000000, (i) => i * 7 & 255));
    await b.upload(big.path, 'big.bin');
    expect(File(p.join(phone.host.root, 'big.bin')).readAsBytesSync(), big.readAsBytesSync());

    final wire = latin1.decode(tunnel.seen);
    expect(wire, isNot(contains('the-readable-secret')));
    expect(wire, isNot(contains(a.peer.secret)));
    expect(wire.toLowerCase(), isNot(contains('fluidlink')));
  });

  test('a tunnel that changes traffic gets nowhere', () async {
    final (a, _) = await leave();
    tunnel.tamper = true;
    a.start();
    await Future.delayed(const Duration(seconds: 4));
    expect(a.online, isFalse);
  });

  test('another computer at the address is refused', () async {
    final (a, _) = await leave();
    a.peer.fingerprint = 'f' * 64;
    a.start();
    await Future.delayed(const Duration(seconds: 3));
    expect(a.online, isFalse);
  });

  test('strangers get an empty answer; old, replayed and changed knocks fail', () async {
    final http = HttpClient();
    for (final path in ['/', '/link', '/v1/info', '/v1/pair/start']) {
      final r = await (await http.getUrl(Uri.parse('http://127.0.0.1:${pc.gate.port}$path'))).close();
      expect(r.statusCode, 404);
      expect(await utf8.decodeStream(r), isEmpty);
      expect(r.headers.value('server'), isNull);
    }
    http.close();
    final k = KnockCheck(), s = {'x': 'secret'};
    final good = knock('secret');
    expect(k.check(good, s), 'x');
    expect(k.check(good, s), isNull, reason: 'replayed');
    expect(k.check(knock('other'), s), isNull);
    expect(k.check(knock('secret', at: DateTime.now().subtract(const Duration(minutes: 3))), s), isNull);
    expect(k.check(knock('secret', stream: 'a'), s, stream: 'b'), isNull);
    expect(k.check('junk', s), isNull);
  });

  test('the remote listener has no linking routes and needs a key, whatever the headers say', () async {
    final c = PeerClient(host: '127.0.0.1', port: pc.server.remotePort, selfId: 'nobody', secret: 'x');
    for (final path in ['/v1/info', '/v1/status']) {
      await expectLater(c.get(path), throwsA(isA<PeerError>().having((e) => e.status, 'status', 401)));
    }
    await expectLater(c.post('/v1/pair/start', {'commit': 'x'}), throwsA(isA<PeerError>().having((e) => e.status, 'status', 401)));
    c.close();
  });

  test('permissions and the connection test hold over the tunnel', () async {
    final (a, _) = await leave();
    a.start();
    await waitFor(() => a.online);
    pc.store.peers[phone.me.id]!.perms.files = false;
    await expectLater(a.get('/v1/fs/list', {'path': ''}), throwsA(isA<PeerError>().having((e) => e.status, 'status', 403)));
    final rows = {for (final r in await phone.test(a).toList()) r.name: r.ok};
    expect(rows['Away-from-home address'], isTrue);
    expect(rows['Home network'], isNull);
    expect(rows['This device is approved'], isTrue);
    expect(rows['Sync'], isTrue);
  });

  test('a linked device learns the other addresses, a VPN one too, but never a public one', () async {
    pc.host.addresses = () async => ['100.101.102.103', '192.168.77.5', '8.8.8.8', '127.0.0.1', 'junk'];
    final a = phone.conns[pc.me.id]!..drop();
    a.poke();
    await waitFor(() => a.online && a.peer.addresses.contains('100.101.102.103'));
    expect(a.peer.addresses, contains('192.168.77.5'));
    expect(a.peer.addresses, isNot(contains('8.8.8.8')));
    expect(a.peer.addresses, isNot(contains('junk')));
  });

  test('turning on "Never use a public address" closes the door and forgets the way', () async {
    final (a, _) = await leave();
    a.start();
    await waitFor(() => a.online);
    pc.setNoPublic(true);
    await waitFor(() => !pc.gate.on && !a.online);
    pc.setNoPublic(false);
    await waitFor(() => pc.gate.on);
  });

  test('texts wait while this device is locked, and arrive after unlocking', () async {
    final a = phone.conns[pc.me.id]!;
    var got = 0;
    final sub = a.changes.listen((e) => got += e['type'] == 'sms' ? 1 : 0);
    await phone.lock.set('4826', pin: true);
    phone.lock.lockNow();
    pc.host.events.add('sms', {'type': 'sms'});
    pc.host.events.add('battery', {'level': 50, 'charging': false});
    await waitFor(() => a.status['battery']?['level'] == 50);
    expect(got, 0);
    expect(await phone.lock.unlock('4826'), isTrue);
    await waitFor(() => got == 1);
    await sub.cancel();
  });

  test('a removed device is cut off at once, at the gate too', () async {
    final (a, _) = await leave();
    a.start();
    await waitFor(() => a.online);
    final secret = a.peer.secret, url = Uri.parse(a.peer.remote!);
    await pc.unlink(pc.store.peers[phone.me.id]!);
    expect(await probeAddress(url, secret), isNotNull);
    await waitFor(() => !a.online || phone.store.peers.isEmpty);
  });

  test('"Never use a public address" is respected', () async {
    final (a, _) = await leave();
    phone.settings.noPublic = true;
    a.start();
    await Future.delayed(const Duration(seconds: 2));
    expect(a.online, isFalse);
  });

  test('the connecting side offers the hybrid post-quantum key exchange', () async {
    final raw = await ServerSocket.bind('127.0.0.1', 0), hello = Completer<List<int>>();
    raw.listen((s) => s.listen((d) => hello.isCompleted ? null : hello.complete(d), onError: (_) {}));
    final c = PeerClient(host: '127.0.0.1', port: raw.port, selfId: 'x');
    unawaited(c.get('/', timeout: const Duration(seconds: 2)).then((_) {}, onError: (_) {}));
    final h = await hello.future;
    c.close();
    await raw.close();
    // Extension 10 (supported groups), then a list that holds 0x11EC, X25519MLKEM768.
    final hex = h.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    expect(RegExp(r'000a00..00..(....)*?11ec').hasMatch(hex), isTrue);
  });

  test('only TLS 1.3 is spoken', () async {
    final r = await Process.run('sh', [
      '-c',
      'openssl s_client -tls1_2 -connect 127.0.0.1:${pc.port} </dev/null 2>&1; echo ===; openssl s_client -tls1_3 -connect 127.0.0.1:${pc.port} </dev/null 2>&1',
    ]);
    final parts = '${r.stdout}'.split('===');
    expect(parts[0], isNot(contains('BEGIN CERTIFICATE')));
    expect(parts[1], contains('TLSv1.3'));
  }, skip: Platform.isLinux ? false : 'needs openssl');
}
