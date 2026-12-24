// The 0.5-style window_manager API is what this app uses on all three desktops.
// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:window_manager/legacy.dart';

import 'app.dart';
import 'core/desktop_entry.dart';
import 'core/util.dart';
import 'mirror/window_app.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  String? arg(String name) => args.where((a) => a.startsWith('--$name=')).map((a) => a.substring(name.length + 3)).firstOrNull;

  if (isDesktop) {
    MediaKit.ensureInitialized();
    await windowManager.ensureInitialized();
  }

  // A device's screen or one of its apps, in a window of its own.
  final mirror = arg('mirror');
  if (mirror != null && isDesktop) {
    await windowManager.waitUntilReadyToShow(const WindowOptions(size: Size(420, 860), minimumSize: Size(240, 320), title: 'FluidLink'), () async {
      await windowManager.show();
      await windowManager.focus();
    });
    runApp(MirrorWindowApp(peerId: mirror, app: arg('app'), title: arg('title')));
    return;
  }

  if (isDesktop) {
    await windowManager.waitUntilReadyToShow(const WindowOptions(size: Size(1240, 820), minimumSize: Size(320, 300), title: 'FluidLink'), () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }
  await engine.init();
  // ignore: unawaited_futures
  DesktopEntry.sync(wanted: engine.settings.appMenu);
  runApp(const FluidApp());
}
