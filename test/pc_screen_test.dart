import 'dart:async';
import 'dart:io';

import 'package:fluidlink/core/client.dart';
import 'package:fluidlink/core/engine.dart';
import 'package:fluidlink/core/pc_input.dart';
import 'package:fluidlink/core/pc_screen.dart';
import 'package:fluidlink/core/screen_lib.dart';
import 'package:fluidlink/core/store.dart';
import 'package:fluidlink/mirror/pc_view.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Stands in for the screen library: sends the frames a test asks for and remembers the input.
class FakeCapture implements Capture {
  void Function(PcPacket p)? out;
  void Function(String why)? end;
  final got = <PcInput>[];
  final log = <String>[];
  bool lock = false;
  int seq = 0, acked = 0;
  @override
  bool available = true;
  @override
  bool asks = false;
  @override
  Future<bool> locked() async => lock;
  @override
  void start({required int size, required int kbps, required int fps, required String token, required void Function(PcPacket p) onPacket, required void Function(String why) onEnd}) {
    log.add('start $token');
    out = onPacket;
    end = onEnd;
    Timer.run(() {
      out?.call(PcPacket.info({'w': 640, 'h': 400, 'screen': 0, 'screens': 2, 'token': asks ? 'next' : ''}));
      frame(true);
    });
  }

  void frame([bool full = false]) => out?.call(PcPacket(0, Uint8List.fromList([1, 2, 3]), seq: ++seq, full: full));
  @override
  void stop() {
    if (out != null) log.add('stop');
    out = null;
  }

  @override
  void ack(int seq) => acked = seq;
  @override
  void restart() {
    log.add('restart');
    frame(true);
  }

  @override
  void rate(int kbps) => log.add('rate');
  @override
  void screen(int index) => log.add('screen $index');
  @override
  void input(PcInput i) => got.add(i);
}

class FakePlayer extends PcPlayer {
  final frames = <bool>[];
  @override
  Future<int?> open(int w, int h) async => texture = 1;
  @override
  Future<void> frame(Uint8List data, bool full) async => frames.add(full);
  @override
  Future<void> close() async => texture = null;
}

void main() {
  test('input messages survive any cut', () {
    final all = [
      const PcMove(0, 65535),
      const PcButton(PcButton.right, true),
      const PcWheel(-120, 240),
      const PcKey(0xffe3, true),
      PcText('Zoë 🙂 ${'x' * 300}'),
      const PcAck(70000),
      const PcPickScreen(1),
      const PcRefresh(),
    ];
    final bytes = [for (final m in all) ...m.encode()];
    for (final step in [1, 3, 7, bytes.length]) {
      final r = PcInputReader();
      final got = <PcInput>[];
      for (var i = 0; i < bytes.length; i += step) {
        got.addAll(r.add(bytes.sublist(i, i + step > bytes.length ? bytes.length : i + step)));
      }
      expect([for (final m in got) ...m.encode()], bytes);
      expect(got.whereType<PcText>().map((t) => t.text).join(), 'Zoë 🙂 ${'x' * 300}');
      expect((got[2] as PcWheel).dx, -120);
      expect(got.where((m) => !m.controls), hasLength(3));
    }
    expect(() => PcInputReader().add([99]), throwsFormatException);
  });

  test('packets survive any cut', () {
    final a = PcPacket(0, Uint8List.fromList(List.filled(5000, 7)), seq: 9, full: true), b = PcPacket.info({'w': 2});
    final bytes = [...a.encode(), ...b.encode()];
    for (final step in [1, 4096, 6000]) {
      final r = PcPacketReader();
      final got = <PcPacket>[];
      for (var i = 0; i < bytes.length; i += step) {
        got.addAll(r.add(bytes.sublist(i, i + step > bytes.length ? bytes.length : i + step)));
      }
      expect(got, hasLength(2));
      expect([got[0].seq, got[0].full, got[0].data.length, got[1].info['w']], [9, true, 5000, 2]);
    }
  });

  test('a slow connection gets less, and more again when it is quick', () {
    final r = PcRate(8000);
    var ms = 0;
    for (var i = 0; i < 10; i++) {
      r.sent(i, ms);
      ms += 800;
      r.arrived(i, ms);
    }
    expect(r.kbps, lessThan(1000));
    for (var i = 10; i < 1500; i++) {
      r.sent(i, ms);
      ms += 30;
      r.arrived(i, ms);
    }
    expect(r.kbps, 8000);
  });

  test('what the phone keyboard changed', () {
    expect(typedChange('ab', 'abc'), (0, 'c'));
    expect(typedChange('teh', 'the '), (2, 'he '));
    expect(typedChange('a🙂', 'a'), (1, ''));
  });

  group('two devices', () {
    late Directory tmp;
    late Engine phone, pc;
    late FakeCapture cap;
    late PeerConn conn;
    late PcAnswer answer;
    var asked = 0, auto = true;

    Future<void> waitFor(bool Function() ok) async {
      final end = DateTime.now().add(const Duration(seconds: 15));
      while (!ok()) {
        if (DateTime.now().isAfter(end)) throw TimeoutException('waited too long');
        await Future.delayed(const Duration(milliseconds: 30));
      }
    }

    Perms perms() => pc.store.peers[phone.me.id]!.perms;
    PcView view() {
      final v = PcView(connect: () async => conn.online ? conn.client! : throw PeerError('offline'), player: FakePlayer());
      phone.onPcScreen = (_, e) => v.onPc(e);
      return v;
    }

    setUpAll(() => HttpOverrides.global = null);
    setUp(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('fluidlink/pill'), (c) async => null);
      tmp = await Directory.systemTemp.createTemp('fluidlink-pc');
      Future<Engine> make(String n, int port) async {
        final e = Engine();
        await e.init(stateDir: p.join(tmp.path, n), firstPort: port);
        return e;
      }

      phone = await make('phone', 18930);
      cap = FakeCapture();
      pc = await make('pc', 18940);
      pc.host.pc.capture = cap;
      answer = PcAnswer.once;
      asked = 0;
      auto = true;
      pc.host.pc.addListener(() {
        final a = pc.host.pc.ask;
        if (auto && a != null && !a.answer.isCompleted) {
          asked++;
          a.answer.complete(answer);
        }
      });
      void approve() {
        final pp = pc.pairPrompt;
        if (pp != null && !pp.answer.isCompleted) pp.answer.complete(true);
      }

      pc.addListener(approve);
      final at = phone.pair(host: '127.0.0.1', port: pc.port);
      await waitFor(() => at.status == 'approved');
      conn = phone.conns[pc.me.id]!..poke();
      await waitFor(() => conn.online);
    });
    tearDown(() async {
      phone.dispose();
      pc.dispose();
      await Future.delayed(const Duration(milliseconds: 300));
      await tmp.delete(recursive: true);
    });

    test('asks first, then the picture comes and clicks go back', () async {
      final v = view();
      await v.start();
      await waitFor(() => v.frames > 0);
      expect([v.status, v.w, v.screens, v.control, asked], ['live', 640, 2, true, 1]);
      await waitFor(() => cap.acked == 1);
      v.moveTo(const Offset(1, 0));
      v.click();
      v.type('hé');
      v.hold(PcKeys.ctrl);
      v.type('C');
      await waitFor(() => cap.got.length >= 8);
      expect((cap.got[0] as PcMove).x, 65535);
      expect((cap.got[3] as PcText).text, 'hé');
      expect([for (final k in cap.got.skip(4)) (k as PcKey).sym], [PcKeys.ctrl, 0x63, 0x63, PcKeys.ctrl]);
      v.pick(1);
      await waitFor(() => cap.log.contains('screen 1'));
      await v.stop();
      await waitFor(() => pc.host.pc.peer == null);
      expect(cap.log.last, 'stop');
      // "Allow this time" was only that.
      final v2 = view();
      await v2.start();
      expect(asked, 2);
      await v2.stop();
    });

    test('no means no, and "always" is remembered', () async {
      answer = PcAnswer.no;
      final v = view();
      await v.start();
      expect([v.status, v.why, v.code], ['ended', 'The computer said no', 403]);
      expect(cap.log, isEmpty);
      expect(perms().askFirst, isTrue);
      answer = PcAnswer.always;
      final v2 = view();
      await v2.start();
      expect(perms().askFirst, isFalse);
      await v2.stop();
      await waitFor(() => pc.host.pc.peer == null);
      final v3 = view();
      await v3.start();
      await waitFor(() => v3.status == 'live');
      expect(asked, 2);
      await v3.stop();
    });

    test('control off counts at once, and turning the screen off ends it', () async {
      final v = view();
      await v.start();
      await waitFor(() => v.frames > 0);
      perms().control = false;
      await pc.screenPerms(pc.store.peers[phone.me.id]!);
      // Also when the phone doesn't care.
      v.control = true;
      v.click();
      v.pick(1);
      await waitFor(() => cap.log.contains('screen 1'));
      expect(cap.got, isEmpty);
      perms().screen = false;
      await pc.screenPerms(pc.store.peers[phone.me.id]!);
      await waitFor(() => v.status == 'ended');
      expect(v.why, 'Turned off on the computer');
      expect(cap.log.last, 'stop');
      final v2 = view();
      await v2.start();
      expect(v2.code, 403);
      expect(asked, 1);
    });

    test('a locked computer shows nothing', () async {
      cap.lock = true;
      final v = view();
      await v.start();
      expect(v.code, 423);
      cap.lock = false;
      final v2 = view();
      await v2.start();
      await waitFor(() => v2.status == 'live');
      cap.lock = true;
      await waitFor(() => v2.status == 'ended');
      expect(v2.why, 'The computer locked');
      expect(pc.host.pc.peer, isNull);
    });

    test('a broken connection comes back without a question', () async {
      final v = view();
      await v.start();
      await waitFor(() => v.frames > 0);
      conn.drop();
      conn.poke();
      await waitFor(() => cap.log.contains('restart'));
      await waitFor(() => !v.broken && v.frames > 1);
      expect(asked, 1);
      v.pause(true);
      await Future.delayed(const Duration(milliseconds: 200));
      v.pause(false);
      await waitFor(() => !v.broken && v.frames > 2);
      expect(asked, 1);
      await v.stop();
    });

    test('stop on the computer, and nobody can come back after it', () async {
      final v = view();
      await v.start();
      await waitFor(() => v.frames > 0);
      pc.host.pc.end('stopped');
      await waitFor(() => v.status == 'ended');
      expect(v.why, 'Stopped on the computer');
      await expectLater(conn.client!.watch('/v1/pc/video', {'resume': '1'}), throwsA(isA<PeerError>().having((e) => e.status, 'status', 410)));
      await expectLater(conn.client!.post('/v1/pc/input', {}), throwsA(isA<PeerError>()));
    });

    test('the desktop asks (Wayland), and its answer is kept', () async {
      cap.asks = true;
      final v = view();
      await v.start();
      await waitFor(() => v.status == 'live');
      expect(pc.settings.screenToken, 'next');
      await v.stop();
    });

    test('cancelling on the phone takes the question away', () async {
      auto = false;
      final gone = Completer<void>();
      pc.host.pc.addListener(() {
        if (pc.host.pc.ask == null && !gone.isCompleted) gone.complete();
      });
      final v = view();
      unawaited(v.start());
      await Future.delayed(const Duration(milliseconds: 500));
      await v.stop();
      await gone.future.timeout(const Duration(seconds: 5));
      expect(pc.host.pc.peer, isNull);
    });
  });
}
