// One of a phone's apps in its own window: the real PC app with this file as its start, on a
// virtual display, and a real Android emulator over adb. Run by scripts/test-app-window.sh, which
// also makes a second user whose app the first user doesn't have, like on a phone with several
// users. Writes a picture of the window for each step to SHOTS and exits with 0 or 1.
import 'dart:async';
import 'dart:io';

import 'package:fluidlink/core/store.dart';
import 'package:fluidlink/main.dart' as app;
import 'package:fluidlink/mirror/mirror_view.dart';
import 'package:fluidlink/mirror/scrcpy.dart';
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

bool _recording = false;

/// Keeps what the video player gets, to look into it afterwards.
Future<void> record(MirrorSession s) async {
  if (_recording || s.videoUrl == null) return;
  _recording = true;
  final out = File(p.join(shots, 'stream.h264')).openWrite();
  final t = Stopwatch()..start();
  (await Socket.connect('127.0.0.1', int.parse(s.videoUrl!.split(':').last))).listen(
    (d) {
      out.add(d);
      stdout.writeln('stream: ${d.length} bytes at ${t.elapsedMilliseconds} ms');
    },
    onDone: out.close,
    onError: (_) {},
  );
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
    await record(s);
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

/// Whether swiping up and holding, over an app on the phone's own screen, shows the recent apps.
Future<bool> recentsWork(String name) async {
  await sh('input -d 0 keyevent KEYCODE_WAKEUP; wm dismiss-keyguard; am start --user current --display 0 -a android.settings.SETTINGS');
  await Future.delayed(const Duration(seconds: 4));
  final size = RegExp(r'(\d+)x(\d+)').firstMatch(await sh('wm size'))!;
  final x = int.parse(size[1]!) ~/ 2, h = int.parse(size[2]!);
  final up = [for (var i = 1; i <= 6; i++) 'input motionevent MOVE $x ${h - 5 - h * i ~/ 14}'].join('; ');
  await sh('input motionevent DOWN $x ${h - 5}; $up; sleep 1; input motionevent MOVE $x ${h - 6 - h * 6 ~/ 14}; input motionevent UP $x ${h - 6 - h * 6 ~/ 14}');
  await Future.delayed(const Duration(seconds: 3));
  await sh('uiautomator dump /data/local/tmp/ui.xml');
  final ui = await sh('cat /data/local/tmp/ui.xml');
  final png = await Process.run('adb', ['-s', serial, 'exec-out', 'screencap', '-p'], stdoutEncoding: null);
  await File(p.join(shots, '$name.png')).writeAsBytes(png.stdout as List<int>);
  final ok = RegExp(r'launcher[^"]*:id/(overview_panel|snapshot|overview_actions_view)').hasMatch(ui);
  stdout.writeln('recent apps, $name: ${ok ? 'work' : 'DO NOT WORK'}');
  await sh('input keyevent KEYCODE_HOME');
  return ok;
}

/// Locks and unlocks the phone while an app window is open.
Future<void> lock() async {
  await sh('input -d 0 keyevent KEYCODE_SLEEP');
  await Future.delayed(const Duration(seconds: 4));
  await sh('input -d 0 keyevent KEYCODE_WAKEUP; wm dismiss-keyguard');
  await Future.delayed(const Duration(seconds: 3));
}

/// How app windows were until 0.4.0: with a launcher and a navigation bar of their own.
class Before extends MirrorSession {
  Before() : super(serial: serial, target: MirrorTarget.app(pkg));
  @override
  List<String> serverArgs() => [...super.serverArgs(), 'vd_system_decorations=true'];
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = Store();
  await store.load();
  store.peers['maya'] = Peer(id: 'maya', name: 'Maya’s phone', kind: 'phone', os: 'Android', fingerprint: 'x', secret: 'x', adbSerial: serial);
  await store.savePeers();
  if (!await recentsWork('phone-1-before')) stdout.writeln('The gesture test itself does not work here');
  await app.main(['--mirror=maya', '--app=$pkg', '--title=Clock']);
  try {
    await check('1-opened');
    await windowManager.setSize(const Size(1000, 700));
    await check('2-wide');
    await windowManager.setSize(const Size(380, 640));
    await check('3-small');
    await windowManager.setFullScreen(true);
    await check('4-whole-screen');
    if (!await recentsWork('phone-2-window-open')) throw StateError('recent apps while the window is open');
    await lock();
    final s = (view()!.widget as MirrorView).session;
    var closed = false;
    s.onAppClosed = () => closed = true;
    await sh('am force-stop --user current $pkg');
    for (var i = 0; i < 20 && !closed; i++) {
      await Future.delayed(const Duration(seconds: 1));
    }
    if (!closed) stdout.writeln(await sh('dumpsys activity activities | grep -E "^Display #|[*] " | cut -c1-160'));
    if (!closed) throw StateError('the window noticed that the app was closed');
    await s.stop();
    await Future.delayed(const Duration(seconds: 3));
    if ((await sh('dumpsys display')).contains('DisplayInfo{"scrcpy"')) throw StateError('the virtual screen is gone after closing');
    if (!await recentsWork('phone-3-window-closed')) throw StateError('recent apps after the window closed');
    // Only to know: does the old way break them here?
    final old = Before();
    await old.start();
    await Future.delayed(const Duration(seconds: 6));
    await lock();
    await recentsWork('phone-4-old-way-open');
    await old.stop();
    await Future.delayed(const Duration(seconds: 3));
    await recentsWork('phone-5-old-way-closed');
    stdout.writeln('ALL OK');
    exit(0);
  } catch (e, st) {
    stdout.writeln('FAILED: $e\n$st');
    exit(1);
  }
}
