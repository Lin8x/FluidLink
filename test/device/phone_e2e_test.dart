// A computer-side FluidLink on this machine, linked to the real FluidLink app on an Android
// phone or emulator over adb tunnels. Run with:
//
//   FL_E2E_SERIAL=emulator-5554 flutter test test/device/phone_e2e_test.dart
//
// The phone must have FluidLink installed and open. The test grants the permissions it needs
// with adb, taps "Link" on the phone, then uses every phone feature over HTTPS.
@Tags(['device'])
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fluidlink/core/engine.dart';
import 'package:fluidlink/mirror/adb.dart';
import 'package:fluidlink/mirror/scrcpy.dart';
import 'package:path/path.dart' as p;

final serial = Platform.environment['FL_E2E_SERIAL'];
const pkg = 'io.github.lin8x.fluidlink';
const hostPort = 18900;

Future<String> adb(List<String> a) async {
  final r = await Process.run('adb', ['-s', serial!, ...a]);
  return '${r.stdout}${r.stderr}';
}

Future<void> waitFor(bool Function() ok, {Duration within = const Duration(seconds: 30)}) async {
  final end = DateTime.now().add(within);
  while (!ok()) {
    if (DateTime.now().isAfter(end)) throw TimeoutException('waited too long');
    await Future.delayed(const Duration(milliseconds: 200));
  }
}

/// Taps the button with [text] on the phone, using the UI tree.
Future<bool> tapText(String text) async {
  await adb(['shell', 'uiautomator', 'dump', '/sdcard/ui.xml']);
  final xml = await adb(['shell', 'cat', '/sdcard/ui.xml']);
  final m = RegExp('(?:text|content-desc)="${RegExp.escape(text)}"[^>]*bounds="\\[(\\d+),(\\d+)\\]\\[(\\d+),(\\d+)\\]"').firstMatch(xml);
  if (m == null) return false;
  final x = (int.parse(m[1]!) + int.parse(m[3]!)) ~/ 2, y = (int.parse(m[2]!) + int.parse(m[4]!)) ~/ 2;
  await adb(['shell', 'input', 'tap', '$x', '$y']);
  return true;
}

void main() {
  if (serial == null) {
    test('phone end-to-end (set FL_E2E_SERIAL to run)', () {}, skip: 'no device');
    return;
  }
  late Engine pc;
  late PeerConn c;

  setUpAll(() async {
    HttpOverrides.global = null;
    // Permissions the person would grant in "Set up this phone".
    await adb(['shell', 'appops', 'set', pkg, 'MANAGE_EXTERNAL_STORAGE', 'allow']);
    for (final perm in ['READ_SMS', 'SEND_SMS', 'RECEIVE_SMS', 'READ_CONTACTS', 'POST_NOTIFICATIONS']) {
      await adb(['shell', 'pm', 'grant', pkg, 'android.permission.$perm']);
    }
    await adb(['shell', 'cmd', 'notification', 'allow_listener', '$pkg/$pkg.NotifService']);
    // The phone's server on 47830 here, and this computer's server on the phone.
    await adb(['forward', 'tcp:47830', 'tcp:47830']);
    await adb(['reverse', 'tcp:$hostPort', 'tcp:$hostPort']);
    await adb(['shell', 'am', 'start', '-n', '$pkg/.MainActivity']);
    await Future.delayed(const Duration(seconds: 3));

    final tmp = await Directory.systemTemp.createTemp('fl-e2e');
    pc = Engine();
    await pc.init(stateDir: p.join(tmp.path, 'state'), firstPort: hostPort);
    final at = pc.pair(host: '127.0.0.1', port: 47830, name: 'phone');
    await waitFor(() => at.status == 'waiting' || at.status == 'failed');
    expect(at.status, 'waiting', reason: at.error);
    // The phone shows "Link <computer>?" with the same code: approve it there.
    var tapped = false;
    for (var i = 0; i < 20 && !tapped; i++) {
      await Future.delayed(const Duration(milliseconds: 500));
      tapped = await tapText('Link');
    }
    expect(tapped, isTrue, reason: 'the phone showed the Link prompt');
    await waitFor(() => at.status != 'waiting');
    expect(at.status, 'approved', reason: at.error);
    c = pc.conns[at.peer!.id]!;
    c.peer.addresses
      ..clear()
      ..add('127.0.0.1');
    c.poke();
    await waitFor(() => c.online);
  });

  tearDownAll(() async {
    await pc.unlink(c.peer);
    pc.dispose();
    await adb(['forward', '--remove', 'tcp:47830']);
    await adb(['reverse', '--remove', 'tcp:$hostPort']);
  });

  test('status: battery, model, what it shares', () async {
    final s = await c.get('/v1/status') as Map;
    expect(s['caps'], containsAll(['files', 'photos', 'notifications', 'messages', 'apps', 'screen']));
    expect(s['battery']['level'], isA<int>());
    expect('${s['model']}', isNotEmpty);
  });

  test('files: list, upload, download, rename, delete and undo', () async {
    final list = await c.get('/v1/fs/list', {'path': ''}) as Map;
    expect([for (final i in list['items']) i['name']], contains('Download'));
    final f = File(p.join(Directory.systemTemp.path, 'fl-e2e-note.txt'))..writeAsStringSync('hello from the computer');
    final at = await c.upload(f.path, 'Download/fl-e2e-note.txt', overwrite: true);
    expect(await adb(['shell', 'cat', '/sdcard/$at']), contains('hello from the computer'));
    final back = await c.download('/v1/fs/read', {'path': at}, p.join(Directory.systemTemp.path, 'fl-e2e-back.txt'));
    expect(File(back).readAsStringSync(), 'hello from the computer');
    await c.post('/v1/fs/op', {'op': 'rename', 'path': at, 'name': 'fl-e2e-renamed.txt'});
    final del = await c.post('/v1/fs/op', {
      'op': 'delete',
      'paths': ['Download/fl-e2e-renamed.txt'],
    }) as Map;
    expect(await adb(['shell', 'ls', '/sdcard/Download/']), isNot(contains('fl-e2e-renamed.txt')));
    await c.post('/v1/fs/op', {'op': 'restore', 'trashed': del['trashed']});
    expect(await adb(['shell', 'ls', '/sdcard/Download/']), contains('fl-e2e-renamed.txt'));
    await c.post('/v1/fs/op', {
      'op': 'delete',
      'paths': ['Download/fl-e2e-renamed.txt'],
    });
  });

  test('photos: a new photo shows up with a thumbnail, and delete has undo', () async {
    // A made-up picture (a small PNG) put in the camera folder.
    final png = File('test/fixtures/IMG_E2E_0001.png');
    await adb(['push', png.path, '/sdcard/DCIM/Camera/IMG_E2E_0001.png']);
    await adb(['shell', 'am', 'broadcast', '-a', 'android.intent.action.MEDIA_SCANNER_SCAN_FILE', '-d', 'file:///sdcard/DCIM/Camera/IMG_E2E_0001.png']);
    Map? hit;
    for (var i = 0; i < 20 && hit == null; i++) {
      await Future.delayed(const Duration(milliseconds: 500));
      final r = await c.get('/v1/photos', {'offset': '0', 'limit': '50'}) as Map;
      hit = List<Map>.from(r['items']).where((x) => x['name'] == 'IMG_E2E_0001.png').firstOrNull;
    }
    expect(hit, isNotNull);
    final rs = await c.client!.download('/v1/photos/thumb', {'id': '${hit!['id']}', 'path': '${hit['path']}', 'size': '128'});
    final bytes = [await for (final b in rs) ...b];
    expect(bytes.take(2).toList(), [0xFF, 0xD8]); // a JPEG
    final del = await c.post('/v1/photos/delete', {
      'paths': [hit['path']],
    }) as Map;
    expect(await adb(['shell', 'ls', '/sdcard/DCIM/Camera/']), isNot(contains('IMG_E2E_0001.png')));
    await c.post('/v1/photos/restore', {'trashed': del['trashed']});
    expect(await adb(['shell', 'ls', '/sdcard/DCIM/Camera/']), contains('IMG_E2E_0001.png'));
    await c.post('/v1/photos/delete', {
      'paths': [hit['path']],
    });
  });

  test('notifications arrive by long polling', () async {
    final got = Completer<RemoteNotif>();
    pc.onRemoteNotif = (_, n) {
      if (n.title == 'E2E title' && !got.isCompleted) got.complete(n);
    };
    // adb shell joins its arguments with spaces, so the quotes go to the phone's shell.
    await adb(['shell', "cmd notification post -t 'E2E title' fl_e2e 'Hello from the test'"]);
    final n = await got.future.timeout(const Duration(seconds: 20));
    expect(n.text, contains('Hello from the test'));
    final list = await c.get('/v1/notifs') as Map;
    expect(list['access'], isTrue);
  });

  test('texts: an incoming SMS shows up in its conversation', () async {
    await Process.run('adb', ['-s', serial!, 'emu', 'sms', 'send', '5550142', 'Your table is ready']);
    Map? thread;
    for (var i = 0; i < 30 && thread == null; i++) {
      await Future.delayed(const Duration(milliseconds: 500));
      final r = await c.get('/v1/sms/threads') as Map;
      expect(r['access'], isTrue);
      thread = List<Map>.from(r['threads']).where((t) => '${t['address']}'.contains('5550142')).firstOrNull;
    }
    expect(thread, isNotNull);
    final msgs = await c.get('/v1/sms/thread', {'id': '${thread!['id']}'}) as List;
    expect(msgs.map((m) => m['body']), contains('Your table is ready'));
  });

  test('clipboard, ring, media and the app list', () async {
    await c.post('/v1/clip', {'text': 'copied on the computer'});
    expect((await c.post('/v1/ring', {'on': true}) as Map)['ringing'], isTrue);
    await c.post('/v1/ring', {'on': false});
    final apps = await c.get('/v1/apps') as List;
    expect(apps.map((a) => a['pkg']), contains('com.android.settings'));
    final rs = await c.client!.download('/v1/appicon', {'pkg': 'com.android.settings'});
    final icon = [await for (final b in rs) ...b];
    expect(icon.take(4).toList(), [0x89, 0x50, 0x4E, 0x47]); // a PNG
  });

  test('adb sees the phone for screen sharing', () async {
    final devs = await Adb.devices();
    expect(devs.map((d) => d.serial), contains(serial));
  });

  for (final target in [const MirrorTarget.screen(), const MirrorTarget.app('com.android.settings')]) {
    test('mirroring sends video and takes input (${target.app ?? 'whole screen'})', () async {
      final s = MirrorSession(serial: serial!, target: target, maxSize: 720);
      await s.start();
      expect(s.status, 'live', reason: s.error ?? s.log);
      // What the video player does: open the relay and read H.264.
      final url = Uri.parse(s.videoUrl!.replaceFirst('tcp://', 'http://'));
      final sock = await Socket.connect(url.host, url.port);
      final got = <int>[];
      final sub = sock.listen(got.addAll);
      await waitFor(() => got.length > 10000, within: const Duration(seconds: 15));
      // H.264 Annex B starts with a start code.
      expect(got.take(3).toList(), [0, 0, 0]);
      s.videoW = 720;
      s.videoH = 1600;
      s.touch(0, 360, 800);
      s.touch(1, 360, 800);
      s.home();
      if (target.app != null) {
        // The app runs on its own display, not the phone's own screen.
        final displays = await adb(['shell', 'dumpsys', 'display']);
        expect(displays, contains('scrcpy'));
      }
      await sub.cancel();
      sock.destroy();
      await s.stop();
    });
  }
}
