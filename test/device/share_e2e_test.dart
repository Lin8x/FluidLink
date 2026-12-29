// Screen sharing without developer options, with the real app on an Android emulator: Android's
// own prompt, the picture, turning, a broken connection, control, and stopping. Pictures and
// the video land in SHOTS. Run with:
//
//   FL_E2E_SERIAL=emulator-5554 SHOTS=out/shots flutter test test/device/share_e2e_test.dart
//
// adb only plays the person's finger here; the app itself never uses it.
@Tags(['device'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fluidlink/core/engine.dart';
import 'package:fluidlink/mirror/phone_share.dart';
import 'package:path/path.dart' as p;

final serial = Platform.environment['FL_E2E_SERIAL'];
final shots = Platform.environment['SHOTS'] ?? 'out/shots';
const pkg = 'io.github.lin8x.fluidlink';
const hostPort = 18900;

Future<String> adb(List<String> a) async {
  final r = await Process.run('adb', ['-s', serial!, ...a]);
  return '${r.stdout}${r.stderr}';
}

Future<String> sh(String c) => adb(['shell', c]);

Future<void> waitFor(FutureOr<bool> Function() ok, String what, {Duration within = const Duration(seconds: 30)}) async {
  final end = DateTime.now().add(within);
  while (!await ok()) {
    if (DateTime.now().isAfter(end)) {
      await shot('failed');
      throw TimeoutException('waited too long: $what');
    }
    await Future.delayed(const Duration(milliseconds: 250));
  }
}

Future<void> shot(String name) async {
  await Directory(shots).create(recursive: true);
  final r = await Process.run('adb', ['-s', serial!, 'exec-out', 'screencap', '-p'], stdoutEncoding: null);
  await File(p.join(shots, '$name.png')).writeAsBytes(r.stdout as List<int>);
}

/// The middle of the screen, without the clock and the other things that change by themselves.
/// Unlike [tree], this leaves accessibility services alone.
Future<Uint8List> pixels() async {
  final r = await Process.run('adb', ['-s', serial!, 'exec-out', 'screencap'], stdoutEncoding: null);
  final b = Uint8List.fromList(r.stdout as List<int>);
  return Uint8List.sublistView(b, b.length * 15 ~/ 100, b.length * 85 ~/ 100);
}

bool differ(Uint8List a, Uint8List b) {
  if (a.length != b.length) return true;
  var n = 0;
  for (var i = 0; i < a.length; i += 41) {
    if (a[i] != b[i]) n++;
  }
  return n > a.length / 41 * .02;
}

Future<String> tree() async {
  await sh('uiautomator dump /sdcard/ui.xml');
  return sh('cat /sdcard/ui.xml');
}

/// Presses the first of [texts] on the screen like a finger that moves a little.
Future<bool> press(List<String> texts) async {
  final xml = await tree();
  if (xml.contains('t responding')) texts = ['Wait']; // the slow emulator's launcher, not FluidLink
  final waiting = texts.length == 1 && texts.first == 'Wait';
  // The exact words first: "Allow" is also how the question above that button starts.
  for (final (t, rest) in [for (final t in texts) (t, ''), for (final t in texts) (t, '[^"]*')]) {
    final m = RegExp('(?:text|content-desc)="${RegExp.escape(t)}$rest"[^>]*bounds="\\[(\\d+),(\\d+)\\]\\[(\\d+),(\\d+)\\]"', caseSensitive: false).firstMatch(xml);
    if (m == null) continue;
    final x = (int.parse(m[1]!) + int.parse(m[3]!)) ~/ 2, y = (int.parse(m[2]!) + int.parse(m[4]!)) ~/ 2;
    await sh('input swipe $x $y ${x + 3} ${y + 3} 70');
    return !waiting;
  }
  return false;
}

Future<void> pressWhenThere(List<String> texts) => waitFor(() => press(texts), 'a button: $texts');

Future<String> front() async => (await sh('dumpsys activity activities')).split('\n').where((l) => l.contains('ResumedActivity')).join(' ');

void main() {
  if (serial == null) {
    test('screen sharing end-to-end (set FL_E2E_SERIAL to run)', () {}, skip: 'no device');
    return;
  }

  test('share, look, control and stop', () async {
    HttpOverrides.global = null;
    await sh('pm grant $pkg android.permission.POST_NOTIFICATIONS');
    // A slow emulator's own "isn't responding" windows would cover the app.
    await sh('settings put global hide_error_dialogs 1');
    await sh('settings put system accelerometer_rotation 0');
    await sh('settings put system user_rotation 0');
    await adb(['forward', 'tcp:47830', 'tcp:47830']);
    await adb(['reverse', 'tcp:$hostPort', 'tcp:$hostPort']);
    await sh('am start -n $pkg/.MainActivity');
    await Future.delayed(const Duration(seconds: 6));
    final tmp = await Directory.systemTemp.createTemp('fl-share');
    final pc = Engine();
    await pc.init(stateDir: p.join(tmp.path, 'state'), firstPort: hostPort);
    var at = pc.pair(host: '127.0.0.1', port: 47830, name: 'phone');
    // A slow emulator can take longer than that to open the app: ask until it answers.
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
    final c = pc.conns[at.peer!.id]!;
    c.peer.addresses
      ..clear()
      ..add('127.0.0.1');
    c.poke();
    await waitFor(() => c.online, 'online');
    expect(c.can('screenShare'), isTrue);

    // 0. Ringing it shows a notification that stops it, and the computer hears about that.
    await sh('input keyevent 3');
    await Future.delayed(const Duration(seconds: 2));
    var stopped = false;
    final ringSub = c.changes.where((e) => e['type'] == 'ring' && e['on'] == false).listen((_) => stopped = true);
    final rang = await c.post('/v1/ring', {'on': true}) as Map;
    expect(rang['notice'], isTrue);
    await Future.delayed(const Duration(seconds: 1));
    await shot('0-ringing');
    await sh('cmd statusbar expand-notifications');
    await Future.delayed(const Duration(seconds: 2));
    await shot('0-ringing-shade');
    await pressWhenThere(['Stop ringing', 'Tap to stop']);
    await waitFor(() => stopped, 'the computer hears that the ringing stopped');
    await ringSub.cancel();
    await Future.delayed(const Duration(seconds: 1));
    expect(await tree(), isNot(contains('is ringing this device')));
    await sh('cmd statusbar collapse');

    PhoneShare? s;
    pc.onScreen = (_, e) => s?.onPhone(e);
    final video = BytesBuilder();
    var sizes = 0; // H.264 parameter sets seen: one for each start of the encoder
    Future<Socket> player(PhoneShare x) async {
      await waitFor(() => x.videoUrl != null, 'player port');
      final u = Uri.parse(x.videoUrl!.replaceFirst('tcp://', 'http://'));
      final k = await Socket.connect(u.host, u.port);
      k.listen((d) {
        video.add(d);
        for (var i = 0; i + 4 < d.length; i++) {
          if (d[i] == 0 && d[i + 1] == 0 && d[i + 2] == 0 && d[i + 3] == 1 && d[i + 4] & 0x1f == 7) sizes++;
        }
      }, onError: (_) {});
      return k;
    }

    // 1. FluidLink isn't open on the phone: a notification asks.
    await sh('input keyevent 3');
    await Future.delayed(const Duration(seconds: 2));
    s = PhoneShare.to(c, maxSize: 1280);
    unawaited(s.start());
    await Future.delayed(const Duration(seconds: 2));
    await shot('1-notification');
    await sh('cmd statusbar expand-notifications');
    await Future.delayed(const Duration(seconds: 2));
    await shot('2-shade');
    await pressWhenThere(['Show']);
    await Future.delayed(const Duration(seconds: 3));
    await shot('3-prompt');
    await pressWhenThere(['Share screen', 'Start now', 'Start']);
    await waitFor(() => s!.status != 'starting', 'the picture');
    expect(s.status, 'live', reason: s.endedWhy);
    expect(s.control, isFalse);
    final k = await player(s);
    await waitFor(() => video.length > 3000, 'video');
    expect(sizes, greaterThan(0));

    // 2. The page about control shows by itself, once. Turn the switch on by hand.
    await Future.delayed(const Duration(seconds: 3));
    await shot('4-control-page');
    await pressWhenThere(['Open the switch']);
    await Future.delayed(const Duration(seconds: 3));
    await shot('5-accessibility');
    await pressWhenThere(['FluidLink control']);
    await Future.delayed(const Duration(seconds: 2));
    await shot('6-switch');
    await pressWhenThere(['Use FluidLink control', 'Use service', 'Off']);
    await Future.delayed(const Duration(seconds: 2));
    await shot('7-warning');
    await pressWhenThere(['Allow', 'OK']);
    await waitFor(() => s!.control, 'the computer hears that control is on');
    await Future.delayed(const Duration(seconds: 2));
    await shot('8-control-on');

    // 3. Control: open settings' search from here, type, and tap.
    final size = RegExp(r'(\d+)x(\d+)').allMatches(await sh('wm size')).last;
    s.videoW = int.parse(size[1]!);
    s.videoH = int.parse(size[2]!);
    await sh('am start -a android.settings.APP_SEARCH_SETTINGS');
    await Future.delayed(const Duration(seconds: 5));
    final tapAt = (s.videoW / 2, s.videoH * .08);
    s.touch(0, tapAt.$1, tapAt.$2);
    s.touch(1, tapAt.$1, tapAt.$2);
    await Future.delayed(const Duration(seconds: 2));
    s.text('batteryx');
    s.key(67); // Backspace
    await Future.delayed(const Duration(seconds: 4));
    await shot('9-typed');
    expect(await tree(), contains('battery'));
    // Reading the screen like that switches accessibility services off and on again.
    await waitFor(() => s!.control, 'control again');
    await Future.delayed(const Duration(seconds: 2));
    s.home();
    await waitFor(() async => RegExp('launcher', caseSensitive: false).hasMatch(await front()), 'Home');

    // Drags and the wheel move a list: its top goes away and comes back.
    await sh('am start -a android.settings.SETTINGS');
    await waitFor(() async => (await tree()).contains('Network'), 'the settings');
    Future<void> drag(double from, double to) async {
      final x = s!;
      for (var attempt = 1; ; attempt++) {
        // Reading the screen switches control off and on again; the news of that takes a moment.
        await Future.delayed(const Duration(seconds: 2));
        await waitFor(() => x.control, 'control after reading the screen');
        await Future.delayed(const Duration(seconds: 1));
        final was = await pixels();
        x.touch(0, x.videoW * .5, x.videoH * from);
        for (var i = 1; i <= 15; i++) {
          await Future.delayed(const Duration(milliseconds: 16));
          x.touch(2, x.videoW * .5, x.videoH * (from + (to - from) * i / 15));
        }
        x.touch(1, x.videoW * .5, x.videoH * to);
        await Future.delayed(const Duration(seconds: 3));
        // Right after that switching, a slow emulator can still lose a drag. Nobody else does it.
        if (attempt == 3 || differ(was, await pixels())) return;
        printOnFailure('drag $attempt was lost');
      }
    }

    final before = video.length;
    await drag(.75, .2);
    await shot('10-drag');
    expect(await tree(), isNot(contains('Network')));
    expect(video.length, greaterThan(before));
    await waitFor(() => s!.control, 'control after reading the screen');
    await Future.delayed(const Duration(seconds: 1));
    for (var i = 0; i < 6; i++) {
      s.scroll(s.videoW * .5, s.videoH * .5, 0, 3);
      await Future.delayed(const Duration(milliseconds: 500));
    }
    await Future.delayed(const Duration(seconds: 2));
    await shot('10-wheel');
    expect(await tree(), contains('Network'));
    // A quick drag at home opens the list of apps.
    await waitFor(() => s!.control, 'control after reading the screen');
    s.home();
    await Future.delayed(const Duration(seconds: 2));
    await drag(.7, .17);
    await shot('10-apps');
    s.back();
    await Future.delayed(const Duration(seconds: 3)); // or it would close what opens next

    // 4. Turning the phone starts the picture again at the new shape.
    Future<void> turn(int r) async {
      await sh('settings put system user_rotation $r');
      await sh('wm user-rotation lock $r || wm set-user-rotation lock $r');
    }

    Future<bool> wide() async {
      // The phone's own screen and the shared copy are both listed, in any order.
      final all = RegExp(r'cur=(\d+)x(\d+)').allMatches(await sh('dumpsys window displays'));
      return all.any((m) => int.parse(m[1]!) > int.parse(m[2]!));
    }

    await sh('am start -a android.settings.SETTINGS');
    await Future.delayed(const Duration(seconds: 2));
    await waitFor(() async => (await front()).contains('settings'), 'the settings in front');
    var had = sizes;
    // Several times: Android sometimes announces a turn before the new size can be read.
    for (var i = 0; i < 4; i++) {
      had = sizes;
      await turn(1);
      await waitFor(wide, 'the emulator itself to turn');
      await waitFor(() => sizes > had, 'a new picture size after turning, round $i');
      await Future.delayed(const Duration(seconds: 2));
      had = sizes;
      await turn(0);
      await waitFor(() => sizes > had, 'a new picture size after turning back, round $i');
      await Future.delayed(const Duration(seconds: 2));
    }
    await Future.delayed(const Duration(seconds: 3));

    // 5. The connection breaks: it comes back without asking.
    had = sizes;
    c.drop();
    c.poke();
    await waitFor(() => sizes > had && s!.status == 'live', 'the picture after a broken connection');
    await sh('input keyevent 3');
    await Future.delayed(const Duration(seconds: 2));
    await File(p.join(shots, 'video.h264')).writeAsBytes(video.toBytes());

    // 6. The next time is just one prompt, straight away.
    await s.stop();
    await waitFor(() async => (await c.get('/v1/screen') as Map)['sharing'] == false, 'stopped');
    k.destroy();
    await Future.delayed(const Duration(seconds: 1));
    s = PhoneShare.to(c);
    unawaited(s.start());
    await Future.delayed(const Duration(seconds: 3));
    await shot('11-second-time');
    await pressWhenThere(['Share screen', 'Start now', 'Start']);
    await waitFor(() => s!.status == 'live', 'the second share');

    // 7. The phone's screen goes off: sharing ends and says why.
    await sh('input keyevent 223');
    await waitFor(() => s!.status == 'ended', 'the end after locking');
    await waitFor(() => s!.endedWhy != null, 'the reason');
    expect(s.endedWhy, contains('locked'));
    expect((await c.get('/v1/screen') as Map)['sharing'], isFalse);
    pc.dispose();
  }, timeout: const Timeout(Duration(minutes: 8)));
}
