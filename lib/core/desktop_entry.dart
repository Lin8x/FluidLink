import 'dart:io';

import 'package:path/path.dart' as p;

import 'host.dart';

/// On Linux, an AppImage installs nothing by itself, so the desktop can't match its window to an
/// app: it shows a generic icon and FluidLink isn't in the app menu. On start, FluidLink adds its
/// own menu entry and icon to ~/.local/share (pointing at the AppImage, wherever it is now),
/// unless a package already installed one or it's switched off in Settings.
///
/// A tool like Gear Lever may have made an entry for the same AppImage. Two entries for one app
/// break pinning: the window belongs to one, and a pin of the other stays a second icon. So
/// FluidLink then uses that entry (with the right window class) and drops its own, unless its own
/// is the pinned one.
class DesktopEntry {
  static const id = 'io.github.lin8x.fluidlink';

  static String get _apps => p.join(homeDir, '.local', 'share', 'applications');
  static String get _file => p.join(_apps, '$id.desktop');
  static String get _icon => p.join(homeDir, '.local', 'share', 'icons', 'hicolor', '256x256', 'apps', '$id.png');

  static bool get applies => Platform.isLinux && Platform.environment['APPIMAGE'] != null;

  /// A package (.deb, the install script) already put an entry in the menu.
  static bool get _packaged => File('/usr/share/applications/$id.desktop').existsSync() || File('/usr/local/share/applications/$id.desktop').existsSync();

  static bool get installed => File(_file).existsSync();

  /// The fields of the main section of a .desktop file (not its extra actions).
  static Map<String, String> _fields(String text) {
    final out = <String, String>{};
    var main = false;
    for (final l in text.split('\n')) {
      if (l.startsWith('[')) main = l.trim() == '[Desktop Entry]';
      final i = l.indexOf('=');
      if (main && i > 0) out.putIfAbsent(l.substring(0, i).trim(), () => l.substring(i + 1).trim());
    }
    return out;
  }

  /// Whether [text] is a menu entry that opens the whole app from [appImage]. Shortcuts to one
  /// phone app pass arguments, so they don't count.
  static bool opensApp(String text, String appImage) {
    final f = _fields(text);
    if (f['NoDisplay'] == 'true' || f['Hidden'] == 'true') return false;
    final exec = f['Exec'] ?? '';
    for (final cmd in ['"${appImage.replaceAll('"', r'\"')}"', appImage]) {
      final i = exec.indexOf(cmd);
      if (i < 0 || !RegExp(r'^(env (\S+=\S* )*)?$').hasMatch(exec.substring(0, i))) continue;
      return RegExp(r'^( %[a-zA-Z])*$').hasMatch(exec.substring(i + cmd.length));
    }
    return false;
  }

  /// [text] with the window class set to [wmClass], or without one when it's null.
  static String withClass(String text, String? wmClass) {
    final out = <String>[];
    var main = false;
    for (final l in text.split('\n')) {
      if (l.startsWith('[')) main = l.trim() == '[Desktop Entry]';
      if (main && RegExp(r'^StartupWMClass\s*=').hasMatch(l)) continue;
      out.add(l);
      if (main && wmClass != null && l.startsWith('[')) out.add('StartupWMClass=$wmClass');
    }
    return out.join('\n');
  }

  /// Gives other entries for [appImage] in [apps] FluidLink's window class, and takes it off
  /// shortcuts to phone apps, which would claim the main window. Says whether another entry for
  /// the app exists, and whether any file changed.
  static Future<({bool other, bool changed})> adopt(Directory apps, String appImage) async {
    var other = false, changed = false;
    if (!apps.existsSync()) return (other: false, changed: false);
    for (final f in apps.listSync().whereType<File>()) {
      final name = p.basename(f.path);
      if (!name.endsWith('.desktop') || name == '$id.desktop') continue;
      try {
        final text = f.readAsStringSync();
        final app = opensApp(text, appImage);
        final shortcut = name.startsWith('fluidlink-') && _fields(text)['StartupWMClass'] == id;
        if (!app && !shortcut) continue;
        if (!app || _fields(text)['StartupWMClass'] != id) {
          await f.writeAsString(withClass(text, app ? id : null));
          changed = true;
        }
        if (app) other = true;
      } catch (_) {}
    }
    return (other: other, changed: changed);
  }

  /// Whether FluidLink's own entry is pinned to the Plasma or GNOME taskbar.
  static Future<bool> _pinned() async {
    try {
      final f = File(p.join(homeDir, '.config', 'plasma-org.kde.plasma.desktop-appletsrc'));
      if (f.existsSync() && f.readAsStringSync().contains('$id.desktop')) return true;
    } catch (_) {}
    try {
      return '${(await Process.run('gsettings', ['get', 'org.gnome.shell', 'favorite-apps'])).stdout}'.contains('$id.desktop');
    } catch (_) {
      return false;
    }
  }

  /// Lets the menu and taskbar notice now, not at the next login.
  static Future<void> _refresh() async {
    await Process.run('update-desktop-database', [_apps]).catchError((_) => ProcessResult(0, 0, '', ''));
    await Process.run('kbuildsycoca6', []).catchError((_) => ProcessResult(0, 0, '', ''));
  }

  static Future<void> sync({required bool wanted}) async {
    if (!applies || _packaged) return;
    final appImage = Platform.environment['APPIMAGE']!;
    final found = await adopt(Directory(_apps), appImage);
    if (!wanted || (found.other && !await _pinned())) {
      final had = installed;
      await remove();
      if (had || found.changed) await _refresh();
      return;
    }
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
      if (f.existsSync() && f.readAsStringSync() == entry && File(_icon).existsSync()) {
        if (found.changed) await _refresh();
        return;
      }
      await Directory(_apps).create(recursive: true);
      await f.writeAsString(entry);
      if (File(bundleIcon).existsSync()) {
        await Directory(p.dirname(_icon)).create(recursive: true);
        await File(bundleIcon).copy(_icon);
      }
      await _refresh();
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
