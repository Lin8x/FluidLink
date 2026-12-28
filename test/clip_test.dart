import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fluidlink/core/clip.dart';

void main() {
  test('modes: who sends, who receives', () {
    expect(ClipMode.auto.sends && ClipMode.auto.receives, isTrue);
    expect(ClipMode.send.sends && !ClipMode.send.receives, isTrue);
    expect(!ClipMode.receive.sends && ClipMode.receive.receives, isTrue);
    expect(!ClipMode.off.sends && !ClipMode.off.receives, isTrue);
    expect(ClipMode.parse('nonsense'), ClipMode.off);
  });

  test('a copy that just arrived is not sent back (no ping-pong)', () {
    final r = ClipRules();
    expect(r.takeRemote(ClipItem(text: 'hi'), auto: true, mode: ClipMode.auto, syncOn: true), isTrue);
    expect(r.takeLocal(ClipItem(text: 'hi')), isFalse);
    expect(r.takeLocal(ClipItem(text: 'new')), isTrue);
    expect(r.takeLocal(ClipItem(text: 'new')), isFalse);
  });

  test('automatic copies only where this side receives, and only with sync on', () {
    final r = ClipRules();
    expect(r.takeRemote(ClipItem(text: 'a'), auto: true, mode: ClipMode.send, syncOn: true), isFalse);
    expect(r.takeRemote(ClipItem(text: 'a'), auto: true, mode: ClipMode.off, syncOn: true), isFalse);
    expect(r.takeRemote(ClipItem(text: 'a'), auto: true, mode: ClipMode.auto, syncOn: false), isFalse);
    // Sent on purpose: always.
    expect(r.takeRemote(ClipItem(text: 'a'), auto: false, mode: ClipMode.off, syncOn: false), isTrue);
  });

  test('too big or empty is skipped', () {
    final r = ClipRules();
    expect(r.takeLocal(ClipItem(text: '')), isFalse);
    expect(r.takeLocal(ClipItem(text: 'x' * (kClipMaxText + 1))), isFalse);
    expect(r.takeLocal(ClipItem(png: Uint8List(kClipMaxPicture + 1))), isFalse);
  });

  test('pictures round-trip through the wire format', () {
    final i = ClipItem(png: Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3]));
    final back = ClipItem.fromJson(i.toJson(auto: true));
    expect(back.png, i.png);
    expect(back.hash, i.hash);
  });

  test('password managers\' secret markers are recognised', () {
    expect(DesktopClip.isSecret(['text/plain', 'x-kde-passwordManagerHint']), isTrue);
    expect(DesktopClip.isSecret(['UnicodeText', 'ExcludeClipboardContentFromMonitorProcessing']), isTrue);
    expect(DesktopClip.isSecret(['public.utf8-plain-text', 'org.nspasteboard.ConcealedType']), isTrue);
    expect(DesktopClip.isSecret(['text/plain', 'UTF8_STRING']), isFalse);
  });
}
