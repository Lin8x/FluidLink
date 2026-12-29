import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluidlink/core/client.dart';
import 'package:fluidlink/core/pc_input.dart';
import 'package:fluidlink/core/pc_screen.dart';
import 'package:fluidlink/mirror/pc_view.dart';
import 'package:fluidlink/ui/screen_switches.dart';
import 'package:fluidlink/ui/use_pc.dart';
import 'package:fluidlink/ui/widgets.dart';
import 'package:fluidlink/app.dart';
import 'package:fluidlink/core/engine.dart';
import 'package:fluidlink/core/store.dart';
import 'package:fluidlink/mirror/adb.dart';
import 'package:fluidlink/mirror/mirror_view.dart';
import 'package:fluidlink/mirror/phone_share.dart';
import 'package:fluidlink/ui/away.dart';
import 'package:fluidlink/ui/devices.dart';
import 'package:fluidlink/ui/link.dart';
import 'package:fluidlink/ui/screen.dart';
import 'package:fluidlink/ui/security.dart';
import 'package:fluidlink/ui/share_phone.dart';
import 'package:fluidlink/ui/steps.dart';
import 'package:fluidlink/ui/tools.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// The linking, PIN, away-from-home and device pages, at a phone, a desktop and a very short size.
/// Set SHOTS=folder to save a picture of each.
void main() {
  final shots = Platform.environment['SHOTS'];
  late Directory tmp;
  final shot = GlobalKey();

  setUpAll(() async {
    Adb.disabled = true;
    tmp = await Directory.systemTemp.createTemp('fluidlink-pages');
    await engine.init(stateDir: p.join(tmp.path, 'state'), firstPort: 49930);
    engine.settings
      ..deviceName = 'Studio PC'
      ..checkUpdates = false;
    engine.store.peers['p1'] = Peer(id: 'p1', name: 'Maya’s phone', kind: 'phone', os: 'Android', fingerprint: 'ab12' * 16, secret: 's', approvedBy: 'Studio PC', linkedAt: DateTime.now());
    if (shots != null) {
      for (final (fam, path) in [
        ('Roboto Flex', 'assets/fonts/RobotoFlex.ttf'),
        ('MaterialIcons', '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'),
      ]) {
        if (File(path).existsSync()) await (FontLoader(fam)..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())))).load();
      }
    }
  });

  tearDownAll(() async {
    for (final c in engine.conns.values) {
      c.stop();
    }
  });

  Future<void> save(WidgetTester t, String name) async {
    if (shots == null) return;
    await t.runAsync(() async {
      final img = await (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
      final b = await img.toByteData(format: ui.ImageByteFormat.png);
      await File('$shots/$name.png').writeAsBytes(b!.buffer.asUint8List());
    });
  }

  Future<void> open(WidgetTester t, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(RepaintBoundary(key: shot, child: const FluidApp()));
    await t.pump(const Duration(milliseconds: 300));
  }

  Future<void> settle(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }

  final pages = <String, Widget Function()>{
    'link': () => const LinkPage(),
    'approve': () => ApprovePage(PairPrompt('x', 'Maya’s phone', 'phone', '482 913')),
    'linked': () => const LinkedPage(name: 'Maya’s phone'),
    'pin': () => const PinPage(),
    'away': () => const AwayPage(),
    'devices': () => const DevicesPage(),
    'device': () => const DevicePage('p1'),
    'security': () => const SecurityPage(),
    'help': () => const HelpPage(),
    'control': () => const ControlPage(),
    'blocked': () => const ControlPage(blocked: true),
    'share': () => Scaffold(body: SharePhone(conn: engine.conns['p1'] ?? PeerConn(engine, engine.store.peers['p1']!))),
    'ringing': () => Scaffold(
      body: SingleChildScrollView(child: RingSheet(conn: engine.conns['p1'] ?? PeerConn(engine, engine.store.peers['p1']!), notice: false)),
    ),
    'windows': () => AppWindowsPage(engine.conns['p1'] ?? PeerConn(engine, engine.store.peers['p1']!)),
  };

  for (final (shape, size) in [('phone', const Size(390, 844)), ('desktop', const Size(1280, 800)), ('short', const Size(700, 320))]) {
    testWidgets('new pages fit on a $shape window', (t) async {
      await open(t, size);
      for (final e in pages.entries) {
        navKey.currentState!.push(fade<void>(e.value()));
        await settle(t);
        expect(t.takeException(), isNull, reason: e.key);
        await save(t, '$shape-${e.key}');
        navKey.currentState!.popUntil((r) => r.isFirst);
        await settle(t);
      }
    });
  }

  // Before the tests that choose a PIN: these switches ask for it then.
  for (final (shape, size) in [('phone', const Size(390, 844)), ('desktop', const Size(1280, 800)), ('short', const Size(700, 320))]) {
    testWidgets('using a computer from here on a $shape window', (t) async {
      final c = PeerConn(engine, engine.store.peers['p1']!)..online = true;
      engine.conns['p1'] = c;
      addTearDown(() {
        engine.conns.remove('p1');
        pcUse.says.clear();
        pcUse.ended.clear();
      });
      await open(t, size);
      navKey.currentState!.push(
        fade<void>(
          Scaffold(
            body: SingleChildScrollView(child: Column(children: [UsePc(c), ScreenSwitches(c)])),
          ),
        ),
      );
      Future<void> look(String name, String text) async {
        await settle(t);
        expect(t.takeException(), isNull, reason: name);
        expect(find.textContaining(text), findsWidgets, reason: name);
        await save(t, 'use-$shape-$name');
      }

      pcUse.ended.clear();
      await look('old', 'Update FluidLink there first');
      c.status = {
        'caps': ['pcScreen'],
      };
      pcUse.onEvent(c, {'see': true, 'control': true, 'ask': true});
      await look('start', 'Someone at the PC allows it');
      pcUse.onEvent(c, {'see': false, 'control': true, 'ask': true});
      await look('off', 'doesn’t show its screen');
      pcUse.onEvent(c, {'see': true, 'control': true, 'ask': false});
      await look('always', 'It opens right away');
      pcUse.ended['p1'] = ('The computer is locked', 423);
      pcUse.onEvent(c, {'see': true, 'control': true, 'ask': false});
      await look('locked', 'is locked');

      // The computer's own switches.
      final perms = c.peer.perms;
      await t.ensureVisible(find.text('Ask here first'));
      await settle(t);
      await t.runAsync(() async {
        await t.tap(find.text('Ask here first'));
        await Future.delayed(const Duration(milliseconds: 100)); // saved to disk
      });
      await settle(t);
      expect(perms.askFirst, isFalse);
      engine.host.pc.peer = 'p1';
      await t.runAsync(() async {
        await t.tap(find.text('Ask here first'));
        await Future.delayed(const Duration(milliseconds: 100)); // saved to disk
      });
      await settle(t);
      expect(perms.askFirst, isTrue, reason: 'asking again takes access away, which always works');
      await t.runAsync(() async {
        await t.tap(find.text('Ask here first'));
        await Future.delayed(const Duration(milliseconds: 100)); // saved to disk
      });
      await look('frozen', 'you can only take access away');
      expect(perms.askFirst, isTrue);
      engine.host.pc.peer = null;
      navKey.currentState!.popUntil((r) => r.isFirst);
      await settle(t);

      // The question.
      final a = PcAsk('p1');
      engine.host.pc.ask = a;
      final ctx = navKey.currentContext!;
      unawaited(showSheet<void>(ctx, (_) => PcAskSheet(a), dismissible: false));
      await look('ask', 'wants to use this PC');
      await t.ensureVisible(find.textContaining('Always allow Maya'));
      await settle(t);
      await t.tap(find.textContaining('Always allow Maya'));
      await settle(t);
      expect(a.answer.isCompleted, isTrue);
      expect(await a.answer.future, PcAnswer.always);
      engine.host.pc.ask = null;
      navKey.currentState!.popUntil((r) => r.isFirst);
      await settle(t);
      // Answered, it closes itself and nothing else, however often the state changes.
      final again = PcAsk('p1');
      engine.host.pc.ask = again;
      navKey.currentState!.push(fade<void>(const Scaffold(body: Text('the page behind'))));
      unawaited(showSheet<void>(ctx, (_) => PcAskSheet(again), dismissible: false));
      await settle(t);
      engine.host.pc.ask = null;
      engine.host.pc
        ..notifyListeners()
        ..notifyListeners();
      await settle(t);
      expect(find.byType(PcAskSheet), findsNothing);
      expect(find.text('the page behind'), findsOneWidget);
      navKey.currentState!.popUntil((r) => r.isFirst);
      await settle(t);

      // The computer's screen.
      final v = _View()..w = 1600;
      v.h = 1000;
      v.screens = 2;
      v.status = 'live';
      v.control = true;
      v.frames = 1;
      navKey.currentState!.push(fade<void>(PcLive(view: v, name: 'Studio PC')));
      await look('live', 'Screen 1');
      if (shape == 'phone') {
        final pad = t.getCenter(find.byType(Trackpad));
        await t.tapAt(pad);
        await t.pump(const Duration(milliseconds: 100));
        expect(v.sent.whereType<PcButton>().map((b) => (b.button, b.down)), [(PcButton.left, true), (PcButton.left, false)]);
        v.sent.clear();
        await t.dragFrom(pad, const Offset(60, 0));
        await t.pump();
        expect(v.sent.whereType<PcMove>().last.x, greaterThan(33000));
        expect(v.sent.whereType<PcButton>(), isEmpty);
        v.sent.clear();
        await t.tap(find.text('Right'));
        await t.pump();
        expect(v.sent.whereType<PcButton>().map((b) => b.button), [PcButton.right, PcButton.right]);
        v.sent.clear();
        // A tap on the picture clicks right there: a quarter from the left, a quarter down.
        final r = t.getRect(find.bySemanticsLabel('The computer’s screen'));
        await t.tapAt(Offset(r.left + r.width / 4, r.top + r.height / 4));
        await t.pump(const Duration(milliseconds: 100));
        final m = v.sent.whereType<PcMove>().last;
        expect((m.x / 65535 * 4 - 1).abs(), lessThan(.05));
        expect((m.y / 65535 * 4 - 1).abs(), lessThan(.05));
        v.sent.clear();
        await t.tap(find.text('Keys'));
        await settle(t);
        final field = find.byType(TextField);
        String now() => t.widget<TextField>(field).controller!.text;
        await t.enterText(field, '${now()}hi');
        await t.enterText(field, now().substring(0, now().length - 1));
        await t.tap(find.text('Ctrl'));
        await t.pump();
        await t.enterText(field, '${now()}c');
        await t.testTextInput.receiveAction(TextInputAction.send);
        await t.pump();
        expect(v.sent.whereType<PcText>().map((x) => x.text), ['hi']);
        expect(v.sent.whereType<PcKey>().where((k) => k.down).map((k) => k.sym), [PcKeys.backspace, PcKeys.ctrl, 0x63, PcKeys.enter]);
        await look('keys', 'Esc');
        await t.tap(find.text('Zoom'));
        await look('zoom', 'Zoom');
      }
      v.onPc({'control': false});
      if (shape != 'short') await look('look-only', 'Control is turned off');
      v.onPc({'live': false, 'why': 'Stopped on the computer'});
      await settle(t);
      expect(find.byType(PcLive), findsNothing);
      await t.pump(const Duration(seconds: 6));
    });
  }

  testWidgets('approving: compare, choose what to share, approve', (t) async {
    await open(t, const Size(390, 844));
    final pp = PairPrompt('x', 'Maya’s phone', 'phone', '482 913');
    navKey.currentState!.push(fade<void>(ApprovePage(pp)));
    await settle(t);
    expect(find.text('482 913'), findsOneWidget);
    await t.tap(find.text('Yes, they match'));
    await settle(t);
    expect(pp.answer.isCompleted, isFalse, reason: 'nothing links before the last step');
    await t.tap(find.text('Photos and files only'));
    await settle(t);
    await save(t, 'flow-share');
    await t.tap(find.text('Approve and connect'));
    await settle(t);
    expect(await pp.answer.future, isTrue);
    expect(pp.perms.photos && pp.perms.files, isTrue);
    expect(pp.perms.messages || pp.perms.notifications || pp.perms.clipboard || pp.perms.tools, isFalse);
    expect(find.text('Connected'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the guide: every way, step by step, with Back losing nothing', (t) async {
    await open(t, const Size(390, 844));
    navKey.currentState!.push(fade<void>(const AwayPage()));
    await settle(t);
    await t.tap(find.text('Yes'));
    await settle(t);
    await save(t, 'flow-method');
    await t.tap(find.text('Continue'));
    await settle(t);
    for (var i = 1; i < 5; i++) {
      expect(find.text('Step $i of 5'), findsOneWidget);
      await save(t, 'flow-cf$i');
      await t.tap(find.text('I’ve done this'));
      await settle(t);
    }
    expect(find.text('Enter the address'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'not an address');
    await settle(t);
    await t.runAsync(() async {
      await t.tap(find.text('Check'));
      await Future.delayed(const Duration(milliseconds: 100));
    });
    await settle(t);
    expect(find.textContaining('starts with https://'), findsOneWidget);
    await save(t, 'flow-address');
    await t.tap(find.byTooltip('Back'));
    await settle(t);
    await t.tap(find.text('I’ve done this'));
    await settle(t);
    expect(find.text('not an address'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the lock covers the app, and opens with the PIN', (t) async {
    await t.runAsync(() => engine.lock.set('4826', pin: true));
    await open(t, const Size(390, 844));
    engine.lock.lockNow();
    await settle(t);
    expect(find.text('FluidLink is locked'), findsOneWidget);
    await save(t, 'locked');
    t.testTextInput.enterText('4826');
    await settle(t);
    await t.runAsync(() async {
      await t.tap(find.text('Unlock'));
      for (var i = 0; i < 50 && engine.lock.locked; i++) {
        await Future.delayed(const Duration(milliseconds: 100));
      }
    });
    await settle(t);
    expect(engine.lock.locked, isFalse);
    expect(find.text('FluidLink is locked'), findsNothing);
    // Risky things ask again.
    navKey.currentState!.push(fade<void>(const DevicePage('p1')));
    await settle(t);
    await t.scrollUntilVisible(
      find.text('Lost device'),
      200,
      scrollable: find.descendant(of: find.byType(StepPage), matching: find.byType(Scrollable)).first,
    );
    await t.tap(find.text('Lost device'));
    await settle(t);
    await save(t, 'flow-lost');
    await t.tap(find.text('Cut it off'));
    await settle(t);
    expect(find.text('Confirm it’s you'), findsOneWidget);
    expect(engine.store.peers.containsKey('p1'), isTrue);
    await save(t, 'flow-confirm');
    await t.pumpWidget(const SizedBox());
  });

  for (final (name, size, platform, keyboard) in [
    ('phone', const Size(390, 844), TargetPlatform.android, 300.0),
    ('small-phone', const Size(320, 568), TargetPlatform.android, 230.0),
    ('computer', const Size(1280, 800), TargetPlatform.linux, 0.0),
  ]) {
    testWidgets('choosing a PIN on a $name: big, nothing moves when typing it again', (t) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        await open(t, size);
        navKey.currentState!.push(fade<void>(const PinPage()));
        await settle(t);
        final phone = platform == TargetPlatform.android;
        expect(t.testTextInput.isVisible, phone, reason: 'only a phone opens its keyboard');
        t.view.viewInsets = FakeViewPadding(bottom: keyboard);
        await settle(t);
        Future<void> type(String pin) async {
          if (phone) {
            // Straight to the open keyboard: this fails if the box isn't the focused one.
            t.testTextInput.enterText(pin);
          } else {
            for (final d in pin.split('')) {
              await t.tap(find.text(d));
              await t.pump();
            }
          }
          await settle(t);
        }

        final pad = find.byType(PinPad), next = find.text('Continue');
        final at = t.getRect(pad), button = t.getRect(next);
        await save(t, 'pin-$name-1');
        if (phone) expect(at.bottom, lessThanOrEqualTo(button.top), reason: 'above the keyboard and the button');
        await type('1111');
        await t.tap(next);
        await settle(t);
        expect(t.getRect(pad), at, reason: 'an error moves nothing');
        await save(t, 'pin-$name-error');
        await type('482615');
        await t.tap(next);
        await settle(t);
        expect(find.text('Step 2 of 2'), findsOneWidget);
        expect(t.getRect(pad), at);
        expect(t.getRect(next), button);
        expect(t.testTextInput.isVisible, phone, reason: 'the keyboard stays open');
        await type('4826');
        await save(t, 'pin-$name-2');
        if (phone) {
          await type('482616');
        } else {
          // A computer's own keyboard types too.
          await t.sendKeyEvent(LogicalKeyboardKey.digit1, character: '1');
          await t.sendKeyEvent(LogicalKeyboardKey.digit6, character: '6');
          await settle(t);
        }
        if (phone) {
          await t.testTextInput.receiveAction(TextInputAction.done);
        } else {
          await t.tap(next);
        }
        await settle(t);
        expect(find.textContaining('weren’t the same'), findsOneWidget);
        expect(t.getRect(pad), at);
        expect(t.testTextInput.isVisible, phone);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('the lock screen opens the phone keyboard, also after coming back', (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await t.runAsync(() => engine.lock.set('4826', pin: true));
      await open(t, const Size(390, 844));
      engine.lock.lockNow();
      await settle(t);
      expect(t.testTextInput.isVisible, isTrue);
      t.testTextInput.hide();
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused, AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await settle(t);
      expect(t.testTextInput.isVisible, isTrue);
      await save(t, 'locked-android');
      t.testTextInput.enterText('4826');
      await settle(t);
      await t.runAsync(() async {
        await t.testTextInput.receiveAction(TextInputAction.done);
        for (var i = 0; i < 50 && engine.lock.locked; i++) {
          await Future.delayed(const Duration(milliseconds: 100));
        }
      });
      await settle(t);
      expect(engine.lock.locked, isFalse);
      await t.pumpWidget(const SizedBox());
      // Coming back also looks for devices; let that end.
      for (final c in engine.conns.values.toList()) {
        c.stop();
      }
      engine.conns.clear();
      await t.pump(const Duration(seconds: 11));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Unlink is in plain sight, and a phone that comes back is asked about', (t) async {
    final old = engine.store.peers['p1'] ??= Peer(id: 'p1', name: 'Maya’s phone', kind: 'phone', os: 'Android', fingerprint: 'ab12' * 16, secret: 's');
    old.lastSeen = DateTime.now().subtract(const Duration(days: 3));
    final p2 = engine.store.peers['p2'] = Peer(id: 'p2', name: 'Maya’s phone', kind: 'phone', os: 'Android', fingerprint: 'cd34' * 16, secret: 't');
    final c = engine.conns['p2'] = PeerConn(engine, p2)..online = true;
    addTearDown(() {
      engine.conns.remove('p2');
      engine.store.peers.remove('p2');
    });
    for (final (shape, size) in [('phone', const Size(390, 844)), ('desktop', const Size(1280, 800)), ('small', const Size(320, 568)), ('short', const Size(700, 320))]) {
      await open(t, size);
      await save(t, 'dev-$shape-home');
      for (final (name, page) in [('linked', const LinkedPage(name: 'Maya’s phone', id: 'p2') as Widget), ('list', const DevicesPage()), ('one', const DevicePage('p2'))]) {
        navKey.currentState!.push(fade<void>(page));
        await settle(t);
        expect(t.takeException(), isNull, reason: '$shape $name');
        expect(find.text('Is this the same phone as before?'), findsWidgets);
        if (name == 'one') expect(find.text('Unlink this phone').hitTestable(), findsOneWidget, reason: 'seen without scrolling');
        await save(t, 'dev-$shape-$name');
        navKey.currentState!.popUntil((r) => r.isFirst);
        await settle(t);
      }
    }
    await open(t, const Size(390, 844));
    navKey.currentState!.push(fade<void>(const DevicesPage()));
    await settle(t);
    await t.runAsync(() async {
      await t.tap(find.text('No, keep both'));
      await Future.delayed(const Duration(milliseconds: 200));
    });
    await settle(t);
    expect(find.text('Is this the same phone as before?'), findsNothing);
    p2.notSame.clear();
    c.notifyListeners();
    engine.select('p2');
    await settle(t);
    await t.runAsync(() async {
      await t.tap(find.text('Yes, it’s the same'));
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await settle(t);
    for (var i = 0; i < 10 && find.text('Unlink').evaluate().length > 1; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 50))); // each save to disk
      await settle(t);
    }
    expect(engine.store.peers.containsKey('p1'), isFalse);
    expect(find.text('Unlink'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    engine.store.peers['p1'] = old; // for the tests after this one
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('the shared screen: start, waiting, looking, controlling, stopped', (t) async {
    MirrorView.noPlayer = true;
    final c = PeerConn(engine, engine.store.peers['p1']!)..online = true;
    engine.conns['p1'] = c;
    engine.select('p1');
    addTearDown(() {
      engine.conns.remove('p1');
      mirrors.sessions.remove('p1');
    });
    for (final (shape, size) in [('desktop', const Size(1280, 800)), ('narrow', const Size(480, 800)), ('short', const Size(700, 320))]) {
      mirrors.sessions.remove('p1');
      c.status = {};
      await open(t, size);
      navKey.currentState!.push(fade<void>(const Scaffold(body: ScreenPage())));
      Future<void> look(String name, String text) async {
        mirrors.touchForTest();
        await settle(t);
        expect(t.takeException(), isNull, reason: '$shape $name');
        expect(find.textContaining(text), findsWidgets, reason: '$shape $name');
        await save(t, 'screen-$shape-$name');
      }

      await look('old', 'Update FluidLink on the phone first');
      c.status = {
        'caps': ['screenShare'],
      };
      await look('start', 'See Maya’s phone here');
      final s = PhoneShare.to(c)..waiting = true;
      mirrors.sessions['p1'] = s;
      await look('waiting', 'Tap Show on the phone');
      s
        ..waiting = false
        ..status = 'live';
      await look('look', 'You can look, but not click yet');
      final player = t.state(find.byType(MirrorView));
      s.control = true;
      await look('control', 'Waiting for the first picture');
      expect(find.text('Turn on control'), findsNothing);
      expect(t.state(find.byType(MirrorView)), same(player), reason: 'the video player must survive control being turned on');
      s
        ..status = 'ended'
        ..endedWhy = 'The phone locked, so sharing stopped';
      await look('ended', 'The phone locked');
      expect(find.text('Start again'), findsOneWidget);
      navKey.currentState!.popUntil((r) => r.isFirst);
      await settle(t);
    }
  });
}

class _NoPlayer extends PcPlayer {
  @override
  Future<void> close() async {}
}

/// Remembers what would go to the computer.
class _View extends PcView {
  final sent = <PcInput>[];
  _View() : super(connect: () async => throw PeerError('not in this test'), player: _NoPlayer());
  @override
  void send(PcInput m) {
    if (control || !m.controls) sent.add(m);
  }
}
