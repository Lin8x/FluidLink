// The real PC app being seen and used from a phone: built with this file as its start and run on
// a virtual display (or a Windows test machine) by scripts/test-use-pc.sh. A second FluidLink in
// here plays the phone; the question, the bar with Stop, the capture, the video and the mouse and
// keyboard are the real thing. Pictures, the received video and a log land in SHOTS.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:fluidlink/app.dart';
import 'package:fluidlink/core/engine.dart';
import 'package:fluidlink/core/pc_input.dart';
import 'package:fluidlink/main.dart' as app;
import 'package:fluidlink/mirror/pc_view.dart';
import 'package:fluidlink/ui/widgets.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

final shots = Platform.environment['SHOTS'] ?? 'out/shots';
final _log = File(p.join(shots, 'log.txt'));

void say(String s) {
  stdout.writeln(s);
  _log.writeAsStringSync('$s\n', mode: FileMode.append, flush: true);
}

Future<void> waitFor(FutureOr<bool> Function() ok, String what, [int seconds = 20]) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (!await ok()) {
    if (DateTime.now().isAfter(end)) throw TimeoutException('waited too long: $what');
    await Future.delayed(const Duration(milliseconds: 100));
  }
  say('OK $what');
}

void check(bool ok, String what) {
  if (!ok) throw StateError(what);
  say('OK $what');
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

Future<void> picture(String name) async {
  if (Platform.isLinux) {
    await Process.run('import', ['-window', 'root', p.join(shots, '$name.png')]);
  } else {
    final f = p.join(shots, '$name.png').replaceAll('/', r'\');
    await Process.run('powershell', [
      '-Command',
      "Add-Type -AssemblyName System.Windows.Forms,System.Drawing; \$b=[System.Windows.Forms.Screen]::PrimaryScreen.Bounds; \$i=New-Object System.Drawing.Bitmap \$b.Width,\$b.Height; [System.Drawing.Graphics]::FromImage(\$i).CopyFromScreen(0,0,0,0,\$i.Size); \$i.Save('$f')",
    ]);
  }
}

/// Keeps the video in a file any player opens (IVF).
class Recorder extends PcPlayer {
  final _f = File(p.join(shots, 'got.ivf')).openSync(mode: FileMode.write);
  int n = 0, bytes = 0, full = 0;
  @override
  Future<int?> open(int w, int h) async {
    if (texture == null) {
      final h0 = ByteData(32)
        ..setUint32(0, 0x444b4946) // DKIF
        ..setUint16(6, 32, Endian.little)
        ..setUint32(8, 0x56503930) // VP90
        ..setUint16(12, w, Endian.little)
        ..setUint16(14, h, Endian.little)
        ..setUint32(16, 30, Endian.little)
        ..setUint32(20, 1, Endian.little);
      _f.writeFromSync(h0.buffer.asUint8List());
    }
    return texture = 1;
  }

  @override
  Future<void> frame(Uint8List data, bool isFull) async {
    final h = ByteData(12)
      ..setUint32(0, data.length, Endian.little)
      ..setUint64(4, n++, Endian.little);
    _f
      ..writeFromSync(h.buffer.asUint8List())
      ..writeFromSync(data);
    bytes += data.length;
    if (isFull) full++;
  }

  @override
  Future<void> close() async => _f.flushSync();
}

final field = TextEditingController();
final seen = <String>[]; // what the mouse did in the app's window
Offset? hover;

/// Covers the app's window and writes down what reaches it.
class Target extends StatelessWidget {
  const Target({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerHover: (e) => hover = e.position,
      onPointerDown: (e) => seen.add('down ${e.buttons}'),
      onPointerUp: (e) => seen.add('up'),
      onPointerSignal: (e) => seen.add('wheel'),
      child: Center(
        child: SizedBox(width: 500, child: TextField(controller: field, autofocus: true, maxLines: 3)),
      ),
    ),
  );
}

/// The linking pages close themselves a moment after linking, and could take this one with them.
Future<void> target() async {
  await Future.delayed(const Duration(seconds: 2));
  navKey.currentState!.popUntil((r) => r.isFirst);
  unawaited(navKey.currentState!.push(fade<void>(const Target())));
  await Future.delayed(const Duration(seconds: 1));
  check(all((w) => w is Target).isNotEmpty, 'the test page shows');
}

Future<void> drive() async {
  final tmp = await Directory.systemTemp.createTemp('fl-use');
  final phone = Engine();
  await phone.init(stateDir: p.join(tmp.path, 'phone'), firstPort: 18950);
  void approve() {
    final pp = engine.pairPrompt;
    if (pp != null && !pp.answer.isCompleted) pp.answer.complete(true);
  }

  engine.addListener(approve);
  final at = phone.pair(host: '127.0.0.1', port: engine.port);
  await waitFor(() => at.status == 'approved' || at.status == 'failed', 'linked');
  engine.removeListener(approve);
  engine.store.peers[phone.me.id]!
    ..kind = 'phone'
    ..name = 'Maya’s phone';
  final c = phone.conns[at.peer!.id]!..poke();
  await waitFor(() => c.online, 'the phone is online');
  await waitFor(() => c.can('pcScreen'), 'this computer offers its screen');
  await target();

  final got = Recorder();
  final v = PcView(connect: () async => c.client!, player: got);
  phone.onPcScreen = (_, e) => v.onPc(e);
  unawaited(v.start());
  await waitFor(() => all((w) => w is Btn && w.label == 'Allow this time').isNotEmpty, 'the question shows');
  await Future.delayed(const Duration(milliseconds: 600));
  await picture('1-question');
  check(got.n == 0, 'nothing is sent before the answer');
  (all((w) => w is Btn && w.label == 'Allow this time').first.widget as Btn).onTap!();
  await waitFor(() => v.frames > 0 && got.full > 0, 'the picture arrives');
  check(v.w >= 640 && v.h >= 480, 'its size: ${v.w} x ${v.h}, ${v.screens} screen(s)');
  await Future.delayed(const Duration(seconds: 1));
  await picture('2-bar');

  // The mouse. Positions are across the whole screen; the window is somewhere on it.
  final n = got.n;
  v.moveTo(const Offset(.5, .5));
  await Future.delayed(const Duration(milliseconds: 400));
  v.moveTo(const Offset(.52, .55));
  await waitFor(() => hover != null, 'the pointer moves here');
  final a = hover!;
  v.moveTo(const Offset(.57, .55));
  await waitFor(() => hover != a, 'and moves on');
  final ratio = MediaQuery.of(navKey.currentContext!).devicePixelRatio;
  say('moved ${(hover! - a) * ratio}');
  await waitFor(() => got.n > n, 'new pictures while it moves');
  v.moveTo(const Offset(.5, .5));
  await Future.delayed(const Duration(milliseconds: 200));
  v.click();
  await waitFor(() => seen.contains('down 1') && seen.contains('up'), 'a click');
  v.type('hello Zoë 42!');
  await waitFor(() => field.text == 'hello Zoë 42!', 'typing (${field.text})').onError((e, _) => throw StateError('typed: "${field.text}"'));
  v.key(PcKeys.backspace);
  await waitFor(() => field.text == 'hello Zoë 42', 'Backspace');
  v.key(PcKeys.left);
  v.type('x');
  await waitFor(() => field.text == 'hello Zoë 4x2', 'an arrow key');
  v.hold(PcKeys.ctrl);
  v.type('a');
  await Future.delayed(const Duration(milliseconds: 300));
  v.type('y');
  await waitFor(() => field.text == 'y', 'Ctrl and a letter');
  v.scroll(const Offset(0, 60));
  await waitFor(() => seen.contains('wheel'), 'the wheel');
  v.click(PcButton.right);
  await waitFor(() => seen.contains('down 2'), 'the right button');
  await picture('3-used');
  await target();

  // Only look: nothing gets through anymore, the picture goes on.
  final peer = engine.store.peers[phone.me.id]!;
  peer.perms.control = false;
  await engine.screenPerms(peer);
  await waitFor(() => !v.control, 'the phone hears that control is off');
  v.control = true; // a phone that doesn't care
  seen.clear();
  v.click();
  v.type('no');
  await Future.delayed(const Duration(seconds: 1));
  check(seen.isEmpty && !field.text.contains('no'), 'look only means that');
  peer.perms.control = true;

  // The connection breaks and comes back.
  final full = got.full;
  c.drop();
  c.poke();
  await waitFor(() => got.full > full && !v.broken, 'the picture after a broken connection');
  check(engine.host.pc.ask == null, 'without a question');

  // How quick: from moving the pointer to the picture of it.
  await Future.delayed(const Duration(seconds: 1));
  final times = <int>[];
  for (var i = 0; i < 10; i++) {
    final k = got.n, t = Stopwatch()..start();
    v.moveTo(Offset(.4 + i * .02, .5));
    while (got.n == k && t.elapsedMilliseconds < 2000) {
      await Future.delayed(const Duration(milliseconds: 1));
    }
    times.add(t.elapsedMilliseconds);
    await Future.delayed(const Duration(milliseconds: 200));
  }
  times.sort();
  say('delay in ms: $times');
  check(times[5] < 400, 'quick enough');

  engine.host.pc.end('stopped');
  await waitFor(() => v.status == 'ended', 'Stop on the computer');
  check(v.why == 'Stopped on the computer', 'and the phone says so');
  await Future.delayed(const Duration(seconds: 1));
  await picture('4-stopped');
  final last = got.n;
  await Future.delayed(const Duration(seconds: 1));
  check(got.n == last, 'nothing comes after that');
  say('${got.n} pictures, ${got.full} full, ${got.bytes ~/ 1024} KB');
}

Future<void> main(List<String> args) async {
  Directory(shots).createSync(recursive: true);
  if (_log.existsSync()) _log.deleteSync();
  await app.main(args);
  try {
    await Future.delayed(const Duration(seconds: 3));
    await drive();
    say('ALL OK');
    exit(0);
  } catch (e, st) {
    say('FAILED: $e\n$st');
    await picture('failed');
    exit(1);
  }
}
