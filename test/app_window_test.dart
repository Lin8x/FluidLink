import 'package:flutter_test/flutter_test.dart';
import 'package:fluidlink/mirror/scrcpy.dart';

void main() {
  test('the virtual screen has the window’s size in dp, whatever the display’s scale', () {
    for (final ratio in [1.0, 1.5, 2.0]) {
      final d = MirrorSession.displayFor(420, 820, ratio);
      expect(d.w * 160 / d.dpi, closeTo(420, 6));
      expect(d.h * 160 / d.dpi, closeTo(820, 6));
      expect(d.w % 8 + d.h % 8, 0);
    }
  });

  test('reads the virtual screen’s number and the app’s activity', () {
    expect(MirrorSession.displayId('[server] INFO: New display: 1080x1920/400 (id=6)'), 6);
    expect(MirrorSession.displayId('[server] INFO: Device: [Google] google Pixel 7 (Android 17)'), null);
    const out = 'priority=0 preferredOrder=0 match=0x108000 specificIndex=-1 isDefault=false\norg.example.app/.ui.Main\$Start\r\n';
    expect(MirrorSession.launchActivity(out, 'org.example.app'), r'org.example.app/.ui.Main$Start');
    expect(MirrorSession.launchActivity('No activity found\n', 'org.example.app'), null);
  });
}
