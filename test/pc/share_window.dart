// The real PC app showing a shared screen: built with this file as its start and run on a
// virtual display by scripts/test-share-pc.sh. A second FluidLink in here plays the phone and
// sends a test video, so everything from Start to the picture on the screen is the real thing.
// Writes a picture of the window for each step to SHOTS and exits with 0 or 1.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:fluidlink/app.dart';
import 'package:fluidlink/core/engine.dart';
import 'package:fluidlink/main.dart' as app;
import 'package:fluidlink/mirror/mirror_view.dart';
import 'package:fluidlink/ui/shell.dart';
import 'package:fluidlink/ui/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

final shots = Platform.environment['SHOTS'] ?? 'out/shots';

Future<void> waitFor(FutureOr<bool> Function() ok, String what, [int seconds = 20]) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (!await ok()) {
    if (DateTime.now().isAfter(end)) throw TimeoutException('waited too long: $what');
    await Future.delayed(const Duration(milliseconds: 100));
  }
}

List<Element> all(bool Function(Widget w) ok) {
  final r = <Element>[];
  void walk(Element e) {
    if (ok(e.widget)) r.add(e);
    e.visitChildren(walk);
  }

  WidgetsBinding.instance.rootElement!.visitChildren(walk);
  return r;
}

List<Element> text(String t) => all((w) => w is Text && w.data == t);

/// A real click in the middle of [e].
Future<void> click(Element e) async {
  final box = e.renderObject! as RenderBox;
  final at = box.localToGlobal(box.size.center(Offset.zero));
  final g = GestureBinding.instance;
  g.handlePointerEvent(PointerDownEvent(pointer: 900, position: at, kind: PointerDeviceKind.mouse, buttons: kPrimaryMouseButton));
  await Future.delayed(const Duration(milliseconds: 60));
  g.handlePointerEvent(PointerUpEvent(pointer: 900, position: at, kind: PointerDeviceKind.mouse));
  await Future.delayed(const Duration(milliseconds: 400));
}

/// How many clearly different colors the front video shows on the real display: the test video
/// is colorful, a black box or a spinner isn't.
Future<int> colors(String name) async {
  await Directory(shots).create(recursive: true);
  final file = p.join(shots, '$name.png');
  await Process.run('import', ['-window', 'root', file]);
  final img = (await (await ui.instantiateImageCodec(await File(file).readAsBytes())).getNextFrame()).image;
  final d = (await img.toByteData())!;
  final seen = <int>{};
  for (var y = 0; y < img.height; y += 6) {
    for (var x = 0; x < img.width; x += 6) {
      final o = (y * img.width + x) * 4;
      final r = d.getUint8(o) >> 6, g = d.getUint8(o + 1) >> 6, b = d.getUint8(o + 2) >> 6;
      if ((r - g).abs() > 1 || (g - b).abs() > 1 || (r - b).abs() > 1) seen.add(r << 4 | g << 2 | b);
    }
  }
  return seen.length;
}

Future<void> picture(String name) async {
  await waitFor(() => all((w) => w is MirrorView).isNotEmpty, 'the video view ($name)');
  var n = 0;
  // The app's own buttons and icons make up to about 10 colors, the test video more than 20.
  await waitFor(() async => text('Waiting for the first picture…').isEmpty && (n = await colors(name)) >= 18, 'the picture ($name)');
  stdout.writeln('OK $name: the picture shows ($n colors)');
}

Future<void> drive() async {
  final tmp = await Directory.systemTemp.createTemp('fl-pc');
  final phone = Engine();
  await phone.init(stateDir: p.join(tmp.path, 'phone'), firstPort: 18950);
  void approve() {
    final pp = phone.pairPrompt;
    if (pp != null && !pp.answer.isCompleted) pp.answer.complete(true);
  }

  // The phone: Android's part is played here, all of FluidLink's own is real.
  final sock = p.join(tmp.path, 's.sock');
  final video = await File(Platform.environment['VIDEO']!).readAsBytes();
  var sharing = false, control = false, still = false;
  Map state() => {'type': 'screen', 'sharing': sharing, 'control': control, 'reason': ''};
  Timer? feed;
  phone.host.screen.fake = (m, a) async {
    switch (m) {
      case 'screenState':
        return state();
      case 'screenSocket':
        return sock;
      case 'screenAsk':
        sharing = true;
        Timer(const Duration(seconds: 1), () => phone.host.screen.onNative(state()));
      case 'screenAttach':
        final s = await Socket.connect(InternetAddress(sock, type: InternetAddressType.unix), 0);
        s.listen((_) {}, onError: (_) {});
        var i = 0;
        // About as fast as it was filmed; the header comes only once, at the start.
        feed = Timer.periodic(const Duration(milliseconds: 50), (t) {
          if (still) return;
          final n = (i + video.length ~/ 1200).clamp(0, video.length);
          if (n > i) s.add(video.sublist(i, n));
          i = n;
        });
      case 'screenStop':
        sharing = false;
        feed?.cancel();
        phone.host.screen.onNative(state());
    }
    return null;
  };

  phone.addListener(approve);
  final at = engine.pair(host: '127.0.0.1', port: phone.port);
  await waitFor(() => at.status == 'approved' || at.status == 'failed', 'linking');
  final c = engine.conns[at.peer!.id]!;
  c.peer
    ..kind = 'phone'
    ..name = 'Maya’s phone';
  c.poke();
  await waitFor(() => c.online, 'the phone online');
  c.status = {
    ...c.status,
    'caps': [...c.caps, 'screenShare'],
  };
  navKey.currentState!.popUntil((r) => r.isFirst);
  engine.select(c.peer.id);
  shell.go(Place.screen);
  await waitFor(() => all((w) => w is Btn && w.label == 'Start').isNotEmpty, 'Start');
  await click(text('Start').last);
  await waitFor(() => text('Tap Show on the phone').isNotEmpty, 'the waiting page');
  await picture('1-looking');
  await waitFor(() => text('Turn on control').isNotEmpty, 'Turn on control');
  await Future.delayed(const Duration(seconds: 3));

  control = true;
  phone.host.screen.onNative(state());
  await waitFor(() => text('Turn on control').isEmpty && text('Home').isNotEmpty, 'control on');
  await picture('2-control-on');

  await click(text('Full screen').last);
  await waitFor(() => all((w) => w is MirrorView && w.onExit != null).isNotEmpty, 'full screen');
  await Future.delayed(const Duration(seconds: 1));
  await picture('3-full-screen');
  navKey.currentState!.pop();
  await Future.delayed(const Duration(seconds: 1));
  await picture('4-back-from-full-screen');

  shell.go(Place.home);
  await Future.delayed(const Duration(seconds: 2));
  shell.go(Place.screen);
  await picture('5-back-from-home');

  // A screen that stands still for a while, then moves again.
  still = true;
  await Future.delayed(const Duration(seconds: 9));
  Future<List<int>> now(String name) async {
    await picture(name);
    return File(p.join(shots, '$name.png')).readAsBytes();
  }

  final before = await now('6-still');
  still = false;
  await Future.delayed(const Duration(seconds: 3));
  final after = await now('7-moving-again');
  var same = before.length == after.length;
  for (var i = 0; same && i < before.length; i++) {
    same = before[i] == after[i];
  }
  if (same) throw StateError('the picture froze after the screen stood still');
}

Future<void> main(List<String> args) async {
  await app.main(args);
  try {
    await Future.delayed(const Duration(seconds: 3));
    await drive();
    stdout.writeln('ALL OK');
    exit(0);
  } catch (e, st) {
    stdout.writeln('FAILED: $e\n$st');
    await colors('failed').catchError((_) => 0);
    exit(1);
  }
}
