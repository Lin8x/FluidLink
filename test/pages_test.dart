import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluidlink/app.dart';
import 'package:fluidlink/core/engine.dart';
import 'package:fluidlink/core/store.dart';
import 'package:fluidlink/mirror/adb.dart';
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
    for (final d in ['4', '8', '2', '6']) {
      await t.sendKeyEvent({'4': LogicalKeyboardKey.digit4, '8': LogicalKeyboardKey.digit8, '2': LogicalKeyboardKey.digit2, '6': LogicalKeyboardKey.digit6}[d]!, character: d);
      await t.pump();
    }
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
}
