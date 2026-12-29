// A computer's screen on the phone, with the real app on an Android emulator: starting, Android's
// own video decoder, tapping, typing, leaving the app and coming back, look only, and Stop on the
// computer. The computer is played here with a test video (VIDEO, an IVF file with VP9);
// test/pc/use_pc.dart is the other half, with a real computer. Pictures land in SHOTS. Run with
// scripts/test-use-pc-phone.sh.
@Tags(['device'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fluidlink/core/engine.dart';
import 'package:fluidlink/core/pc_input.dart';
import 'package:fluidlink/core/pc_screen.dart';
import 'package:fluidlink/core/screen_lib.dart';
import 'package:path/path.dart' as p;

import 'share_e2e_test.dart' show adb, hostPort, pkg, press, pressWhenThere, serial, sh, shot, tree, waitFor;

/// Plays the test video, never faster than the phone says it arrives.
class Film implements Capture {
  final frames = <Uint8List>[];
  final got = <PcInput>[];
  late final int w, h;
  int at = 0, seq = 0, acked = 0, restarts = 0;
  bool _needFull = true;
  Timer? _t;

  Film(Uint8List ivf) {
    final d = ByteData.sublistView(ivf);
    w = d.getUint16(12, Endian.little);
    h = d.getUint16(14, Endian.little);
    for (var i = 32; i + 12 <= ivf.length;) {
      final n = d.getUint32(i, Endian.little);
      frames.add(Uint8List.sublistView(ivf, i + 12, i + 12 + n));
      i += 12 + n;
    }
  }

  static bool full(Uint8List f) => f[0] & 4 == 0;
  @override
  bool get available => true;
  @override
  bool get asks => false;
  @override
  Future<bool> locked() async => false;
  @override
  void start({required int size, required int kbps, required int fps, required String token, required void Function(PcPacket p) onPacket, required void Function(String why) onEnd}) {
    _needFull = true;
    Timer.run(() => onPacket(PcPacket.info({'w': w, 'h': h, 'screen': 0, 'screens': 1})));
    _t = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (seq - acked >= 5) return;
      at = (at + 1) % frames.length;
      if (at == 0) _needFull = true;
      while (_needFull && !full(frames[at])) {
        at = (at + 1) % frames.length;
      }
      _needFull = false;
      onPacket(PcPacket(0, frames[at], seq: ++seq, full: full(frames[at])));
    });
  }

  @override
  void stop() => _t?.cancel();
  @override
  void ack(int s) => acked = s;
  @override
  void restart() {
    restarts++;
    acked = seq;
    _needFull = true;
  }

  @override
  void rate(int kbps) {}
  @override
  void screen(int index) {}
  @override
  void input(PcInput i) => got.add(i);
}

/// How many clearly different colors the phone shows: the test video is colorful, a black box
/// or a spinner isn't.
Future<int> colors() async {
  final r = await Process.run('adb', ['-s', serial!, 'exec-out', 'screencap'], stdoutEncoding: null);
  final b = Uint8List.fromList(r.stdout as List<int>);
  final seen = <int>{};
  for (var i = 16; i + 4 < b.length; i += 4 * 37) {
    final r = b[i] >> 6, g = b[i + 1] >> 6, c = b[i + 2] >> 6;
    if ((r - g).abs() > 1 || (g - c).abs() > 1 || (r - c).abs() > 1) seen.add(r << 4 | g << 2 | c);
  }
  return seen.length;
}

void main() {
  if (serial == null) {
    test('using a computer end-to-end (set FL_E2E_SERIAL to run)', () {}, skip: 'no device');
    return;
  }

  test('see the computer, tap, type, leave and come back, stop', () async {
    HttpOverrides.global = null;
    await sh('pm grant $pkg android.permission.POST_NOTIFICATIONS');
    await sh('settings put global hide_error_dialogs 1');
    // Android's own tip about full screen, shown once, would cover the picture.
    await sh('settings put secure immersive_mode_confirmations confirmed');
    await adb(['forward', 'tcp:47830', 'tcp:47830']);
    await adb(['reverse', 'tcp:$hostPort', 'tcp:$hostPort']);
    await sh('am start -n $pkg/.MainActivity');
    await Future.delayed(const Duration(seconds: 5));
    final tmp = await Directory.systemTemp.createTemp('fl-use');
    final pc = Engine();
    await pc.init(stateDir: p.join(tmp.path, 'state'), firstPort: hostPort);
    final film = Film(await File(Platform.environment['VIDEO']!).readAsBytes());
    pc.host.pc.capture = film;
    var at = pc.pair(host: '127.0.0.1', port: 47830, name: 'phone');
    await waitFor(
      () async {
        if (at.status == 'failed') {
          await Future.delayed(const Duration(seconds: 2));
          at = pc.pair(host: '127.0.0.1', port: 47830, name: 'phone');
        }
        return at.status == 'waiting';
      },
      'pairing',
      within: const Duration(seconds: 90),
    );
    await pressWhenThere(['Yes, they match']);
    await pressWhenThere(['Approve and connect']);
    await waitFor(() => at.status != 'waiting', 'approval');
    expect(at.status, 'approved', reason: at.error);
    final peer = at.peer!;
    final c = pc.conns[peer.id]!;
    c.peer.addresses
      ..clear()
      ..add('127.0.0.1');
    c.poke();
    await waitFor(() => c.online, 'online');
    await Future.delayed(const Duration(seconds: 2));
    // Whatever page linking ended on: back to the start, then Screen.
    await sh('am force-stop $pkg');
    await sh('am start -n $pkg/.MainActivity');
    await waitFor(
      () async {
        if ((await tree()).contains('Show the PC')) return true;
        if (await press(['Screen'])) await Future.delayed(const Duration(seconds: 1));
        return false;
      },
      'the Screen page',
      within: const Duration(seconds: 90),
    );
    await shot('use-1-page');

    await pressWhenThere(['Show the PC']);
    await waitFor(() => pc.host.pc.ask != null, 'the question on the computer');
    await Future.delayed(const Duration(seconds: 1));
    await shot('use-2-waiting');
    expect(film.seq, 0);
    pc.host.pc.ask!.answer.complete(PcAnswer.always);
    await waitFor(() => film.acked > 10, 'the phone to receive the video');
    await waitFor(() async => await colors() >= 12, 'the picture on the phone');
    await shot('use-3-picture');

    // A tap on the picture lands there on the computer.
    final m = RegExp('(?:text|content-desc)="[^"]*The computer’s screen[^"]*"[^>]*bounds="\\[(\\d+),(\\d+)\\]\\[(\\d+),(\\d+)\\]"').firstMatch(await tree());
    expect(m, isNotNull, reason: 'the picture has a name for screen readers');
    final [l, t, r, b] = [for (var i = 1; i < 5; i++) int.parse(m![i]!)];
    film.got.clear();
    await sh('input tap ${l + (r - l) ~/ 4} ${t + (b - t) * 3 ~/ 4}');
    await waitFor(() => film.got.whereType<PcButton>().length >= 2, 'the click');
    final mv = film.got.whereType<PcMove>().last;
    expect(mv.x / 65535, closeTo(.25, .03));
    expect(mv.y / 65535, closeTo(.75, .03));

    // The trackpad, below the picture.
    film.got.clear();
    await sh('input swipe ${(l + r) ~/ 2} ${b + 300} ${(l + r) ~/ 2 + 200} ${b + 300} 300');
    await waitFor(() => film.got.whereType<PcMove>().length > 3, 'the pointer moves');
    expect(film.got.whereType<PcMove>().last.x, greaterThan(mv.x));

    // Typing with the phone's own keyboard.
    film.got.clear();
    await pressWhenThere(['Keys']);
    await Future.delayed(const Duration(seconds: 2));
    await shot('use-4-keys');
    await sh('input text hello');
    await sh('input keyevent 67');
    await sh('input keyevent 66');
    String typed() => film.got.whereType<PcText>().map((x) => x.text).join();
    List<int> syms() => [
      for (final k in film.got.whereType<PcKey>())
        if (k.down) k.sym,
    ];
    await waitFor(() => typed() == 'hello' && syms().length >= 2, 'the typing');
    expect(syms(), [0xff08, 0xff0d]);

    // Turned on its side, only the picture.
    await sh('input keyevent 4'); // the keyboard
    await pressWhenThere(['Turn']);
    await Future.delayed(const Duration(seconds: 3));
    await waitFor(() async => await colors() >= 12, 'the picture on its side');
    await shot('use-5-turned');
    await pressWhenThere(['Upright']);
    await Future.delayed(const Duration(seconds: 2));

    // Leaving the app stops the video; coming back goes on without a question.
    await sh('input keyevent 3');
    await Future.delayed(const Duration(seconds: 3));
    final n = film.restarts;
    await sh('am start -n $pkg/.MainActivity');
    await waitFor(() => film.restarts > n, 'going on');
    expect(pc.host.pc.ask, isNull);
    await waitFor(() async => await colors() >= 12, 'the picture after coming back');
    await shot('use-6-back');

    // Look only, decided on the computer.
    peer.perms.control = false;
    await pc.screenPerms(peer);
    await waitFor(() async => (await tree()).contains('Look only'), 'look only');
    await shot('use-7-look-only');

    pc.host.pc.end('stopped');
    await waitFor(() async => (await tree()).contains('Stopped on the computer'), 'the phone says why');
    await shot('use-8-stopped');
    // Always allowed now: it opens right away.
    await pressWhenThere(['Try again']);
    await waitFor(() => pc.host.pc.live, 'without a question');
    await Future.delayed(const Duration(seconds: 2));
    await pressWhenThere(['Stop']);
    await waitFor(() => !pc.host.pc.live, 'Stop on the phone');
    pc.dispose();
  }, timeout: const Timeout(Duration(minutes: 8)));
}
