import 'dart:io';

import 'package:path/path.dart' as p;

import 'host.dart';

/// On Linux, an AppImage installs nothing by itself, so the desktop can't match its window to an
/// app: it shows a generic icon and FluidLink isn't in the app menu. On start, FluidLink adds its
/// own menu entry and icon to ~/.local/share (pointing at the AppImage, wherever it is now),
/// unless a package already installed one or it's switched off in Settings.
class DesktopEntry {
  static const id = 'io.github.lin8x.fluidlink';

  static String get _apps => p.join(homeDir, '.local', 'share', 'applications');
  static String get _file => p.join(_apps, '$id.desktop');
  static String get _icon => p.join(homeDir, '.local', 'share', 'icons', 'hicolor', '256x256', 'apps', '$id.png');

  static bool get applies => Platform.isLinux && Platform.environment['APPIMAGE'] != null;

  /// A package (.deb, the install script) already put an entry in the menu.
  static bool get _packaged => File('/usr/share/applications/$id.desktop').existsSync() || File('/usr/local/share/applications/$id.desktop').existsSync();

  static bool get installed => File(_file).existsSync();

  static Future<void> sync({required bool wanted}) async {
    if (!applies || _packaged) return;
    if (!wanted) return remove();
    final appImage = Platform.environment['APPIMAGE']!;
    final bundleIcon = p.join(p.dirname(Platform.resolvedExecutable), 'data', 'flutter_assets', 'assets', 'icon.png');
    final entry = [
      '[Desktop Entry]',
      'Type=Application',
      'Name=FluidLink',
      'GenericName=Phone link',
      'Comment=Your phone and your computers, as one',
      'Exec="${appImage.replaceAll('"', r'\"')}" %U',
      'Icon=$id',
      'Terminal=false',
      'Categories=Utility;Network;',
      'MimeType=x-scheme-handler/fluidlink;',
      'StartupWMClass=$id',
      'X-AppImage-Path=$appImage',
      '',
    ].join('\n');
    try {
      final f = File(_file);
      if (f.existsSync() && f.readAsStringSync() == entry && File(_icon).existsSync()) return;
      await Directory(_apps).create(recursive: true);
      await f.writeAsString(entry);
      if (File(bundleIcon).existsSync()) {
        await Directory(p.dirname(_icon)).create(recursive: true);
        await File(bundleIcon).copy(_icon);
      }
      // Let the menu and taskbar notice now, not at the next login.
      await Process.run('update-desktop-database', [_apps]).catchError((_) => ProcessResult(0, 0, '', ''));
      await Process.run('kbuildsycoca6', []).catchError((_) => ProcessResult(0, 0, '', ''));
    } catch (_) {}
  }

  static Future<void> remove() async {
    for (final f in [_file, _icon]) {
      try {
        if (File(f).existsSync() && (f == _icon || File(f).readAsStringSync().contains('X-AppImage-Path='))) await File(f).delete();
      } catch (_) {}
    }
  }
}
