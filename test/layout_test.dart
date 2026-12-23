import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fluidlink/app.dart';
import 'package:fluidlink/core/store.dart';
import 'package:fluidlink/mirror/adb.dart';
import 'package:fluidlink/ui/layout.dart';
import 'package:fluidlink/ui/shell.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// Every shape the layout knows, at a typical size, and what it must look like.
const shapes = <String, (Size, WindowShape)>{
  'narrow-tall': (Size(390, 844), WindowShape.narrowTall),
  'medium': (Size(720, 900), WindowShape.medium),
  'wide': (Size(1280, 800), WindowShape.wide),
  'very-wide': (Size(1920, 1000), WindowShape.veryWide),
  'short-wide': (Size(900, 420), WindowShape.shortWide),
  'very-short': (Size(1000, 320), WindowShape.veryShort),
};

void main() {
  late Directory tmp;

  setUpAll(() async {
    Adb.disabled = true;
    tmp = await Directory.systemTemp.createTemp('fluidlink-layout');
    await engine.init(stateDir: p.join(tmp.path, 'state'), firstPort: 49830);
    // Made-up linked devices (offline), so the pages have something to show.
    engine.store.peers['p1'] = Peer(id: 'p1', name: 'Maya’s phone', kind: 'phone', os: 'Android', fingerprint: 'x', secret: 's');
    engine.store.peers['p2'] = Peer(id: 'p2', name: 'Workshop laptop', kind: 'computer', os: 'Linux', fingerprint: 'y', secret: 't');
    engine.settings.selectedPeer = 'p1';
    engine.settings.checkUpdates = false;
  });

  tearDownAll(() async {
    for (final c in engine.conns.values) {
      c.stop();
    }
  });

  Future<void> pumpAt(WidgetTester t, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(const FluidApp());
    await t.pump(const Duration(milliseconds: 300));
  }

  test('breakpoints pick the right shape', () {
    for (final e in shapes.entries) {
      expect(Breakpoints.shapeOf(e.value.$1.width, e.value.$1.height), e.value.$2, reason: e.key);
    }
    // 9:16 windows stay phone-shaped up to the wide breakpoint.
    expect(Breakpoints.shapeOf(700, 1300), WindowShape.narrowTall);
  });

  for (final e in shapes.entries) {
    testWidgets('every page fits at ${e.key}', (t) async {
      await pumpAt(t, e.value.$1);
      for (final place in Place.values) {
        shell.go(place);
        await t.pump(const Duration(milliseconds: 250));
        expect(t.takeException(), isNull, reason: '${place.name} at ${e.key}');
      }
      final bottom = find.byType(NavigationBar);
      expect(bottom.evaluate().isNotEmpty, e.value.$2.bottomNav, reason: 'bottom navigation only on phone-shaped windows');
      shell.go(Place.home);
      await t.pump(const Duration(milliseconds: 250));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/home-${e.key}.png'));
      t.view.reset();
    }, tags: 'golden');
  }

  testWidgets('the open page and typed text survive resizing', (t) async {
    await pumpAt(t, const Size(1280, 800));
    shell.go(Place.settings);
    await t.pump(const Duration(milliseconds: 250));
    await t.enterText(find.byType(TextField).first, 'clip');
    for (final s in [const Size(390, 844), const Size(900, 420), const Size(1920, 1000)]) {
      t.view.physicalSize = s;
      await t.pump(const Duration(milliseconds: 250));
      expect(shell.place, Place.settings);
    }
    t.view.physicalSize = const Size(1280, 800);
    await t.pump(const Duration(milliseconds: 250));
    expect(find.text('clip'), findsWidgets);
    t.view.reset();
  });
}
