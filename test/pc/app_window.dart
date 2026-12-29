// One of a phone's apps in its own window: the real PC app with this file as its start, on a
// virtual display, and a real Android emulator over adb. Run by scripts/test-app-window.sh, which
// also makes a second user whose app the first user doesn't have, like on a phone with several
// users. Writes a picture of the window for each step to SHOTS and exits with 0 or 1.
import 'dart:async';
import 'dart:io';

import 'package:fluidlink/core/store.dart';
import 'package:fluidlink/main.dart' as app;
import 'package:fluidlink/mirror/mirror_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:window_manager/legacy.dart';

final shots = Platform.environment['SHOTS'] ?? 'out/shots';
final serial = Platform.environment['FL_E2E_SERIAL']!;
final pkg = Platform.environment['APP']!;

Future<String> sh(String c) async => '${(await Process.run('adb', ['-s', serial, 'shell', c])).stdout}';

Element? view() {
  Element? r;
  void walk(Element e) {
    if (e.widget is MirrorView) r = e;
    e.visitChildren(walk);
  }

  WidgetsBinding.instance.rootElement!.visitChildren(walk);
  return r;
}

Future<void> shot(String name) async {
  await Directory(shots).create(recursive: true);
  await Process.run('import', ['-window', 'root', p.join(shots, '$name.png')]);
}

/// The app is on its virtual screen, that screen has the window's shape, and both stay so.
Future<void> check(String name) async {
  var good = 0;
  var why = '';
  for (var i = 0; i < 60 && good < 5; i++) {
    await Future.delayed(const Duration(seconds: 1));
    final v = view();
    if (v == null) {
      why = 'no video view';
      continue;
    }
    final s = (v.widget as MirrorView).session;
    final box = (v.renderObject! as RenderBox).size;
    final d = RegExp(r'DisplayInfo\{"scrcpy".*?real (\d+) x (\d+).*?density (\d+)').firstMatch(await sh('dumpsys display'));
    if (d == null) {
      why = 'no virtual screen (${s.status}: ${s.error})';
      continue;
    }
    final w = int.parse(d[1]!), h = int.parse(d[2]!), dp = w * 160 / int.parse(d[3]!);
    final top = await sh('dumpsys activity activities | grep topResumedActivity');
    why = 'window ${box.width}x${box.height}, screen ${w}x$h (${dp.round()} dp wide), video ${s.videoW}x${s.videoH}, apps: ${top.trim()}';
    final shape = (w / h - box.width / box.height).abs() < .03 && (s.videoW / s.videoH - w / h).abs() < .03;
    good = shape && dp > box.width * .8 && dp < box.width * 1.3 && top.contains('$pkg/') ? good + 1 : 0;
  }
  await shot(name);
  if (good < 5) throw StateError('$name: $why');
  stdout.writeln('OK $name: $why');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = Store();
  await store.load();
  store.peers['maya'] = Peer(id: 'maya', name: 'Maya’s phone', kind: 'phone', os: 'Android', fingerprint: 'x', secret: 'x', adbSerial: serial);
  await store.savePeers();
  await app.main(['--mirror=maya', '--app=$pkg', '--title=Clock']);
  try {
    await check('1-opened');
    await windowManager.setSize(const Size(1000, 700));
    await check('2-wide');
    await windowManager.setSize(const Size(380, 640));
    await check('3-small');
    await windowManager.setFullScreen(true);
    await check('4-whole-screen');
    stdout.writeln('ALL OK');
    exit(0);
  } catch (e, st) {
    stdout.writeln('FAILED: $e\n$st');
    exit(1);
  }
}
