import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fluidlink/core/desktop_entry.dart';
import 'package:path/path.dart' as p;

void main() {
  const app = '/home/me/AppImages/fluidlink.appimage';
  String entry(String exec, {String more = ''}) => '[Desktop Entry]\nType=Application\nName=FluidLink\nExec=$exec\nStartupWMClass=fluidlink\n$more';

  test('finds entries that open the app, not shortcuts or other apps', () {
    for (final exec in [app, '$app %U', '"$app" %U', 'env DESKTOPINTEGRATION=1 $app %U']) {
      expect(DesktopEntry.opensApp(entry(exec), app), isTrue, reason: exec);
    }
    for (final exec in ['"$app" "--mirror=abc"', '$app.old %U', '/usr/bin/other $app', 'other']) {
      expect(DesktopEntry.opensApp(entry(exec), app), isFalse, reason: exec);
    }
    expect(DesktopEntry.opensApp(entry(app, more: 'NoDisplay=true\n'), app), isFalse);
  });

  test("another tool's entry gets the window class; its other lines and other apps stay", () async {
    final d = Directory.systemTemp.createTempSync('fl-entry');
    addTearDown(() => d.deleteSync(recursive: true));
    File f(String n) => File(p.join(d.path, n));
    const action = '\n[Desktop Action x]\nName=X\nExec=$app --x\n';
    f('fluidlink.desktop').writeAsStringSync(entry('$app %U', more: 'X-AppImage-Name=FluidLink\n$action'));
    f('fluidlink-1234-maps.desktop').writeAsStringSync('[Desktop Entry]\nExec="$app" "--mirror=1"\nStartupWMClass=${DesktopEntry.id}\n');
    f('music.desktop').writeAsStringSync(entry('/x/music.appimage'));

    final r = await DesktopEntry.adopt(d, app);
    expect(r, (other: true, changed: true));
    final t = f('fluidlink.desktop').readAsStringSync();
    expect('StartupWMClass='.allMatches(t).length, 1);
    expect(t, contains('StartupWMClass=${DesktopEntry.id}\n'));
    expect(t, contains('X-AppImage-Name=FluidLink\n$action'));
    expect(f('fluidlink-1234-maps.desktop').readAsStringSync(), isNot(contains('StartupWMClass')));
    expect(f('music.desktop').readAsStringSync(), entry('/x/music.appimage'));

    expect(await DesktopEntry.adopt(d, app), (other: true, changed: false), reason: 'the next start changes nothing');
  });
}
