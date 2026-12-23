import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

/// A program that can open a picture or file: the system default, or a specific editor.
class Editor {
  final String id; // system | command line | macOS app name
  final String name;
  const Editor(this.id, this.name);
}

/// Finds the photo editors on this computer and opens files in them.
class Editors {
  static const system = Editor('system', 'Default app');

  static bool _onPath(String exe) {
    final sep = Platform.isWindows ? ';' : ':';
    for (final d in (Platform.environment['PATH'] ?? '').split(sep)) {
      if (d.isNotEmpty && File(p.join(d, exe)).existsSync()) return true;
    }
    return false;
  }

  static Future<List<Editor>> installed() async {
    final out = <Editor>[system];
    if (Platform.isLinux) {
      for (final (exe, name) in [
        ('gimp', 'GIMP'),
        ('krita', 'Krita'),
        ('darktable', 'darktable'),
        ('rawtherapee', 'RawTherapee'),
        ('pinta', 'Pinta'),
        ('inkscape', 'Inkscape'),
        ('kolourpaint', 'KolourPaint'),
        ('shotwell', 'Shotwell'),
        ('gthumb', 'gThumb'),
        ('eog', 'Image Viewer'),
      ]) {
        if (_onPath(exe)) out.add(Editor(exe, name));
      }
      for (final (id, name) in [
        ('org.gimp.GIMP', 'GIMP (Flatpak)'),
        ('org.kde.krita', 'Krita (Flatpak)'),
        ('org.darktable.Darktable', 'darktable (Flatpak)'),
        ('com.github.PintaProject.Pinta', 'Pinta (Flatpak)'),
      ]) {
        if (Directory('/var/lib/flatpak/app/$id').existsSync() || Directory(p.join(Platform.environment['HOME'] ?? '', '.local/share/flatpak/app/$id')).existsSync())
          out.add(Editor('flatpak run $id', name));
      }
    } else if (Platform.isMacOS) {
      for (final name in ['Preview', 'Photos', 'Pixelmator Pro', 'Affinity Photo 2', 'Affinity Photo', 'Adobe Photoshop 2025', 'Adobe Photoshop 2026', 'GIMP', 'Krita', 'Acorn']) {
        if (Directory('/Applications/$name.app').existsSync() || Directory('/System/Applications/$name.app').existsSync()) out.add(Editor('app:$name', name));
      }
    } else if (Platform.isWindows) {
      final pf = [Platform.environment['ProgramFiles'], Platform.environment['ProgramFiles(x86)'], Platform.environment['LOCALAPPDATA']].whereType<String>();
      out.add(const Editor('mspaint', 'Paint'));
      for (final (rel, name) in [
        (r'paint.net\paintdotnet.exe', 'Paint.NET'),
        (r'GIMP 3\bin\gimp-3.exe', 'GIMP'),
        (r'GIMP 2\bin\gimp-2.10.exe', 'GIMP'),
        (r'Krita (x64)\bin\krita.exe', 'Krita'),
        (r'Affinity\Photo 2\Photo.exe', 'Affinity Photo'),
      ]) {
        for (final base in pf) {
          final f = p.join(base, rel);
          if (File(f).existsSync()) {
            out.add(Editor(f, name));
            break;
          }
        }
      }
    }
    return out;
  }

  /// Opens [path] in [editorId] (or the system default).
  static Future<void> open(String path, String editorId) async {
    if (editorId == 'system' || editorId == 'ask') {
      if (Platform.isMacOS) {
        await Process.run('open', [path]);
      } else if (Platform.isWindows) {
        await Process.run('cmd', ['/c', 'start', '', path]);
      } else {
        await Process.start('xdg-open', [path], mode: ProcessStartMode.detached);
      }
      return;
    }
    if (Platform.isMacOS && editorId.startsWith('app:')) {
      await Process.run('open', ['-a', editorId.substring(4), path]);
      return;
    }
    final parts = editorId.split(' ');
    if (File(editorId).existsSync()) {
      await Process.start(editorId, [path], mode: ProcessStartMode.detached);
    } else {
      await Process.start(parts.first, [...parts.skip(1), path], mode: ProcessStartMode.detached);
    }
  }

  /// Shows [path] in the system's file manager.
  static Future<void> reveal(String path) async {
    if (Platform.isMacOS) {
      await Process.run('open', ['-R', path]);
    } else if (Platform.isWindows) {
      await Process.run('explorer', ['/select,', path]);
    } else {
      await Process.start('xdg-open', [p.dirname(path)], mode: ProcessStartMode.detached);
    }
  }
}

/// Watches a downloaded copy for saves and calls [onSaved] once each save has settled.
class EditWatch {
  final File file;
  final Future<void> Function() onSaved;
  StreamSubscription<FileSystemEvent>? _sub;
  Timer? _settle;
  DateTime _last;

  EditWatch(this.file, this.onSaved) : _last = file.statSync().modified {
    // Editors often save by writing a new file and renaming it over the old one, so the folder is watched.
    _sub = file.parent.watch().listen((e) {
      if (p.basename(e.path) != p.basename(file.path) && !(e is FileSystemMoveEvent && p.basename(e.destination ?? '') == p.basename(file.path))) return;
      _settle?.cancel();
      _settle = Timer(const Duration(milliseconds: 800), () async {
        if (!file.existsSync()) return;
        final m = file.statSync().modified;
        if (m.isAfter(_last)) {
          _last = m;
          await onSaved();
        }
      });
    });
  }

  void cancel() {
    _settle?.cancel();
    _sub?.cancel();
  }
}
