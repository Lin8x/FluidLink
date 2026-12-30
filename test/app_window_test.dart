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

  test('knows whether the app is still on its screen', () {
    const out =
        'Display #6 (activities from top to bottom):\n  * Task{1 #2 type=standard}\n    * Hist  #0: ActivityRecord{1 u0 org.example.app/.Main t2}\nDisplay #0 (activities from top to bottom):\n  * Task{3 #4 type=home}\n    * Hist  #0: ActivityRecord{2 u0 org.example.home/.Home t4}\nDisplay #7 (activities from top to bottom):\n  * Task{5 #6 type=standard}\n';
    expect(
      [
        for (final id in [6, 0, 7, 8]) MirrorSession.hasPage(out, id),
      ],
      [true, true, false, false],
    );
  });

  test('an app’s screen gets no launcher and never sends Home or Recents to the phone', () {
    final s = MirrorSession(serial: 'x', target: const MirrorTarget.app('org.example.app'));
    expect(s.serverArgs(), contains('vd_system_decorations=false'));
    expect(MirrorSession(serial: 'x').serverArgs().join(), isNot(contains('vd_')));
  });
}
