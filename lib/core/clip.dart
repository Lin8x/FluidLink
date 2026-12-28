import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// How this device shares its clipboard with one linked device.
enum ClipMode {
  auto('Automatic', 'Both ways, as soon as you copy'),
  send('Send only', 'What you copy here goes there'),
  receive('Receive only', 'What you copy there comes here'),
  off('Off', 'Only when you press Send');

  final String label;
  final String hint;
  const ClipMode(this.label, this.hint);

  bool get sends => this == auto || this == send;
  bool get receives => this == auto || this == receive;

  static ClipMode parse(Object? s) => ClipMode.values.firstWhere((m) => m.name == s, orElse: () => ClipMode.off);
}

/// One thing on a clipboard: text or a picture.
class ClipItem {
  final String? text;
  final Uint8List? png;
  final String id;
  final DateTime at;
  final String from; // device name it came from, or '' for this device

  ClipItem({this.text, this.png, String? id, DateTime? at, this.from = ''}) : id = id ?? DateTime.now().microsecondsSinceEpoch.toRadixString(36), at = at ?? DateTime.now();

  bool get isEmpty => (text == null || text!.isEmpty) && (png == null || png!.isEmpty);

  /// Same content, whatever its id: what stops two devices sending the same copy back and forth.
  String get hash => sha256.convert(png ?? utf8.encode(text ?? '')).toString();

  int get size => png?.length ?? utf8.encode(text ?? '').length;

  String get preview {
    if (png != null) return 'Picture (${(png!.length / 1024).ceil()} KB)';
    final t = (text ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
    return t.length > 120 ? '${t.substring(0, 120)}…' : t;
  }

  Map<String, dynamic> toJson({bool auto = false}) => {'id': id, if (text != null) 'text': text, if (png != null) 'png': base64.encode(png!), 'auto': auto};

  static ClipItem fromJson(Map j, {String from = ''}) =>
      ClipItem(id: '${j['id'] ?? ''}'.isEmpty ? null : '${j['id']}', text: j['text'] as String?, png: j['png'] is String ? base64.decode(j['png'] as String) : null, from: from);
}

/// Largest text and picture FluidLink passes along (bigger copies are skipped, not cut).
const kClipMaxText = 1 << 20; // 1 MB
const kClipMaxPicture = 8 << 20; // 8 MB

/// The clipboard on computers, beyond the plain text Flutter offers: pictures, and whether a
/// password manager marked the copy as secret (so it never leaves this computer).
class DesktopClip {
  static bool get _wayland => Platform.isLinux && (Platform.environment['WAYLAND_DISPLAY'] ?? '').isNotEmpty;

  static Future<ProcessResult?> _run(String exe, List<String> args, {bool binary = false}) async {
    try {
      return await Process.run(exe, args, stdoutEncoding: binary ? null : utf8).timeout(const Duration(seconds: 3));
    } catch (_) {
      return null;
    }
  }

  /// The kinds of content on the clipboard (MIME types on Linux, format names elsewhere).
  static Future<List<String>> types() async {
    ProcessResult? r;
    if (Platform.isLinux) {
      r = _wayland ? await _run('wl-paste', ['--list-types']) : await _run('xclip', ['-selection', 'clipboard', '-t', 'TARGETS', '-o']);
    } else if (Platform.isMacOS) {
      r = await _run('osascript', ['-e', 'clipboard info']);
    } else if (Platform.isWindows) {
      r = await _run('powershell', ['-NoProfile', '-STA', '-Command', 'Add-Type -AssemblyName System.Windows.Forms; [System.Windows.Forms.Clipboard]::GetDataObject().GetFormats() -join "`n"']);
    }
    if (r == null || r.exitCode != 0) return const [];
    return const LineSplitter().convert('${r.stdout}').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  }

  /// Marked secret by a password manager: KDE's x-kde-passwordManagerHint, Windows'
  /// ExcludeClipboardContentFromMonitorProcessing (and CanIncludeInClipboardHistory = 0, which
  /// can only be told apart by its presence here), macOS' org.nspasteboard.ConcealedType.
  static bool isSecret(List<String> types) => types.any((t) {
    final l = t.toLowerCase();
    return l.contains('x-kde-passwordmanagerhint') ||
        l.contains('excludeclipboardcontentfrommonitorprocessing') ||
        l.contains('canincludeinclipboardhistory') ||
        l.contains('org.nspasteboard.concealedtype') ||
        l.contains('org.nspasteboard.transienttype');
  });

  static Future<bool> secret() async => isSecret(await types());

  /// Text, read without needing the window in front where the system allows it (Wayland).
  static Future<String?> readText() async {
    if (_wayland) {
      final r = await _run('wl-paste', ['--no-newline', '--type', 'text/plain']);
      if (r != null && r.exitCode == 0) return '${r.stdout}';
    }
    return null; // the caller falls back to Flutter's clipboard
  }

  static Future<Uint8List?> readPicture() async {
    ProcessResult? r;
    if (Platform.isLinux) {
      r = _wayland ? await _run('wl-paste', ['--type', 'image/png'], binary: true) : await _run('xclip', ['-selection', 'clipboard', '-t', 'image/png', '-o'], binary: true);
      if (r == null || r.exitCode != 0) return null;
      final b = r.stdout as List<int>;
      return _isPng(b) ? Uint8List.fromList(b) : null;
    }
    final tmp = File('${Directory.systemTemp.path}/fluidlink-clip-${DateTime.now().microsecondsSinceEpoch}.png');
    try {
      if (Platform.isMacOS) {
        r = await _run('osascript', ['-e', 'set f to open for access POSIX file "${tmp.path}" with write permission', '-e', 'write (the clipboard as «class PNGf») to f', '-e', 'close access f']);
      } else if (Platform.isWindows) {
        r = await _run('powershell', [
          '-NoProfile',
          '-STA',
          '-Command',
          'Add-Type -AssemblyName System.Windows.Forms; \$i = [System.Windows.Forms.Clipboard]::GetImage(); if (\$i) { \$i.Save("${tmp.path}", [System.Drawing.Imaging.ImageFormat]::Png) } else { exit 1 }',
        ]);
      }
      if (r == null || r.exitCode != 0 || !tmp.existsSync()) return null;
      final b = await tmp.readAsBytes();
      return _isPng(b) ? b : null;
    } finally {
      if (tmp.existsSync()) await tmp.delete().catchError((_) => tmp);
    }
  }

  static Future<bool> writePicture(Uint8List png) async {
    final tmp = File('${Directory.systemTemp.path}/fluidlink-clip-in.png');
    await tmp.writeAsBytes(png);
    try {
      if (Platform.isLinux) {
        // Both keep running to serve the clipboard until something else is copied.
        final p = _wayland ? await Process.start('wl-copy', ['--type', 'image/png']) : await Process.start('xclip', ['-selection', 'clipboard', '-t', 'image/png', '-i']);
        p.stdin.add(png);
        await p.stdin.close();
        return true;
      }
      if (Platform.isMacOS) {
        final r = await _run('osascript', ['-e', 'set the clipboard to (read (POSIX file "${tmp.path}") as «class PNGf»)']);
        return r?.exitCode == 0;
      }
      if (Platform.isWindows) {
        final r = await _run('powershell', [
          '-NoProfile',
          '-STA',
          '-Command',
          'Add-Type -AssemblyName System.Windows.Forms; Add-Type -AssemblyName System.Drawing; [System.Windows.Forms.Clipboard]::SetImage([System.Drawing.Image]::FromFile("${tmp.path}"))',
        ]);
        return r?.exitCode == 0;
      }
    } catch (_) {}
    return false;
  }

  static bool _isPng(List<int> b) => b.length > 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47;
}

/// Decides what happens with a copy, so the rules are in one place (and tested):
/// what's sent where, what's taken in, and what's ignored because it just came from there.
class ClipRules {
  String? _lastHash; // the last content seen on this device's clipboard, from anywhere

  /// A copy made on this device: should it go out? (Not if it's the item that just arrived.)
  bool takeLocal(ClipItem item) {
    if (item.isEmpty) return false;
    if (item.text != null && item.size > kClipMaxText) return false;
    if (item.png != null && item.size > kClipMaxPicture) return false;
    final h = item.hash;
    if (h == _lastHash) return false;
    _lastHash = h;
    return true;
  }

  /// A copy from another device: apply it here? Automatic copies only when this device receives
  /// from that one; a copy someone sent on purpose always.
  bool takeRemote(ClipItem item, {required bool auto, required ClipMode mode, required bool syncOn}) {
    if (item.isEmpty) return false;
    if (auto && (!syncOn || !mode.receives)) return false;
    final h = item.hash;
    if (auto && h == _lastHash) return false;
    _lastHash = h;
    return true;
  }
}
