import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fluidlink/core/lock.dart';
import 'package:fluidlink/core/store.dart';

void main() {
  late Directory tmp;
  late Store store;
  late AppLock lock;
  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('fluidlink-lock');
    store = Store();
    await store.load(override: tmp.path);
    lock = AppLock(store);
    await lock.init();
  });
  tearDown(() => tmp.delete(recursive: true));

  test('easy PINs are refused', () {
    for (final p in ['1234', '4321', '1111', '000000', '1212', '1987', '2024', '123', '12a4', '1234567890123']) {
      expect(AppLock.problem(p, pin: true), isNotNull, reason: p);
    }
    for (final p in ['4826', '903174', '730915286401']) {
      expect(AppLock.problem(p, pin: true), isNull, reason: p);
    }
    expect(AppLock.problem('short', pin: false), isNotNull);
    expect(AppLock.problem('a much longer one', pin: false), isNull);
  });

  test('starts locked, opens with the right PIN only, and the PIN is not on disk', () async {
    expect(lock.locked, isFalse, reason: 'no PIN yet');
    await lock.set('4826', pin: true);
    final again = AppLock(store);
    await again.init();
    expect(again.locked, isTrue);
    expect(await again.unlock('4827'), isFalse);
    expect(again.locked, isTrue);
    expect(await again.unlock('4826'), isTrue);
    expect(again.locked, isFalse);
    expect(File('${tmp.path}/lock.json').readAsStringSync(), isNot(contains('4826')));
  });

  test('wrong tries are slowed down, also after a restart', () async {
    await lock.set('4826', pin: true);
    for (var i = 0; i < 5; i++) {
      expect(await lock.check('0000'), isFalse);
    }
    expect(lock.wait.inSeconds, greaterThan(20));
    final again = AppLock(store);
    await again.init();
    expect(again.wait.inSeconds, greaterThan(20));
    expect(await again.check('4826'), isFalse, reason: 'still waiting');
  });

  test('a damaged lock file stays locked, and forgetting the PIN cuts the links first', () async {
    await lock.set('4826', pin: true);
    File('${tmp.path}/lock.json').writeAsStringSync('{broken');
    final again = AppLock(store);
    await again.init();
    expect(again.locked, isTrue);
    expect(await again.unlock('4826'), isFalse);
    var cut = false;
    await again.forget(() async => cut = true);
    expect(cut, isTrue);
    expect(again.locked, isFalse);
    expect(File('${tmp.path}/lock.json').existsSync(), isFalse);
  });

  test('locks after the chosen time away and holds texts meanwhile', () async {
    await lock.set('4826', pin: true);
    store.settings.lockAfter = 5;
    lock.setFront(false);
    expect(lock.holding, isFalse);
    lock.setFront(true);
    expect(lock.locked, isFalse);
    store.settings.lockAfter = 0;
    lock.setFront(false);
    expect(lock.locked, isTrue);
    expect(lock.holding, isTrue);
    store.settings.holdTexts = false;
    expect(lock.holding, isFalse);
  });
}
