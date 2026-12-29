import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/engine.dart';
import '../core/store.dart';
import 'adb.dart';
import 'phone_share.dart';
import 'scrcpy.dart';

/// Where a device's screen is reachable over adb, or why it isn't.
enum AdbState { noTools, noDevice, unauthorized, ready }

/// Finds a linked device's adb connection, runs screen sessions, and opens the device's
/// screen or one of its apps in a window of its own.
class Mirrors extends ChangeNotifier {
  final Engine engine;
  Mirrors(this.engine) {
    engine.onScreen = (c, e) {
      if (e['type'] == 'screenOffer') {
        // "Share my screen" was pressed on the phone.
        unawaited(startShare(c));
        onOffer?.call(c);
        return;
      }
      final s = sessions[c.peer.id];
      if (s is PhoneShare) s.onPhone(e);
    };
  }

  /// A phone started sharing by itself: show it.
  void Function(PeerConn c)? onOffer;

  List<AdbDevice> devices = [];
  bool hasTools = false;
  bool downloading = false;
  double progress = 0;
  String? downloadError;
  final Map<String, MirrorSession> sessions = {}; // peer id -> the in-app session

  Future<void> refresh() async {
    hasTools = await Adb.find() != null;
    devices = hasTools ? await Adb.devices() : [];
    notifyListeners();
  }

  /// The adb device that is [c]'s phone: the one used last time, the one at its address,
  /// one with the same model, or the only one plugged in.
  Future<AdbDevice?> deviceFor(PeerConn c) async {
    if (devices.isEmpty) await refresh();
    final ready = devices;
    AdbDevice? pick;
    pick = ready.where((d) => d.serial == c.peer.adbSerial).firstOrNull;
    pick ??= ready.where((d) => d.ip.isNotEmpty && d.ip == c.host).firstOrNull;
    final model = c.model.toLowerCase();
    if (pick == null && model.isNotEmpty) pick = ready.where((d) => d.model.toLowerCase() == model).firstOrNull;
    if (pick == null && model.isNotEmpty) {
      for (final d in ready.where((d) => d.ready)) {
        try {
          if ((await Adb.prop(d.serial, 'ro.product.model')).toLowerCase() == model) {
            pick = d;
            break;
          }
        } catch (_) {}
      }
    }
    pick ??= ready.length == 1 ? ready.first : null;
    if (pick != null && pick.ready && pick.serial != c.peer.adbSerial) {
      c.peer.adbSerial = pick.serial;
      unawaited(engine.store.savePeers().catchError((_) {}));
    }
    return pick;
  }

  Future<AdbState> stateFor(PeerConn c) async {
    await refresh();
    if (!hasTools) return AdbState.noTools;
    final d = await deviceFor(c);
    if (d == null) return AdbState.noDevice;
    if (d.state == 'unauthorized') return AdbState.unauthorized;
    if (!d.ready) return AdbState.noDevice;
    return AdbState.ready;
  }

  /// Wireless debugging: pair with the code the phone shows, then connect.
  Future<void> pairWireless(PeerConn c, String hostPort, String code) async {
    await Adb.pair(hostPort, code);
    final ip = hostPort.split(':').first;
    // The connect port is announced over mDNS; wait a moment for it.
    for (var i = 0; i < 10; i++) {
      final near = await Adb.wirelessNearby();
      final hit = near.where((h) => h.startsWith('$ip:')).firstOrNull;
      if (hit != null) {
        await Adb.connect(hit);
        break;
      }
      await Future.delayed(const Duration(milliseconds: 700));
    }
    await refresh();
  }

  Future<void> connectWireless(String hostPort) async {
    await Adb.connect(hostPort);
    await refresh();
  }

  (int, int, int) _quality() => switch (engine.settings.quality) {
    'sharp' => (2560, 16000000, 60),
    'smooth' => (1280, 6000000, 60),
    'saver' => (960, 2000000, 30),
    _ => (1920, 8000000, 60),
  };

  /// Starts showing [c]'s screen (or one app on a virtual screen) here.
  Future<MirrorSession?> start(PeerConn c, {MirrorTarget target = const MirrorTarget.screen()}) async {
    final d = await deviceFor(c);
    if (d == null || !d.ready) return null;
    final (size, rate, fps) = _quality();
    final s = MirrorSession(serial: d.serial, target: target, maxSize: size, bitRate: rate, maxFps: fps, stayAwake: engine.settings.keepAwake, screenOff: engine.settings.screenOffWhileMirroring);
    if (!target.virtual) {
      await sessions.remove(c.peer.id)?.stop();
      sessions[c.peer.id] = s;
    }
    notifyListeners();
    await s.start();
    notifyListeners();
    return s;
  }

  /// Shows [c]'s screen without adb: the phone asks the person there, then it starts.
  Future<void> startShare(PeerConn c) async {
    final old = sessions[c.peer.id];
    if (old is PhoneShare && old.status != 'ended') return;
    await old?.stop();
    final (size, rate, fps) = _quality();
    final s = PhoneShare.to(c, maxSize: size, bitRate: rate, maxFps: fps, stayAwake: engine.settings.keepAwake);
    s.addListener(notifyListeners);
    sessions[c.peer.id] = s;
    notifyListeners();
    await s.start();
  }

  /// Start pressed: over adb when that is set up and there right now, else by asking the phone.
  Future<void> begin(PeerConn c) async => await stateFor(c) == AdbState.ready ? start(c) : startShare(c);

  void touchForTest() => notifyListeners();

  /// Moves the shared screen into its own window, without asking on the phone again.
  Future<void> moveToWindow(PeerConn c) async {
    final s = sessions[c.peer.id];
    if (s is PhoneShare) {
      await s.leave();
      sessions.remove(c.peer.id);
      notifyListeners();
    } else {
      await stop(c);
    }
    await openWindow(c.peer, label: c.peer.name);
  }

  Future<void> stop(PeerConn c) async {
    await sessions.remove(c.peer.id)?.stop();
    notifyListeners();
  }

  // ------------------------------------------------------------------ platform tools

  /// Downloads Google's Android platform tools (adb) into FluidLink's own folder.
  Future<void> downloadTools() async {
    downloading = true;
    progress = 0;
    downloadError = null;
    notifyListeners();
    final base = (await getApplicationSupportDirectory()).path;
    final zip = File(p.join(base, 'platform-tools.zip'));
    try {
      final http = HttpClient();
      final rq = await http.getUrl(Uri.parse(Adb.toolsUrl));
      final rs = await rq.close();
      if (rs.statusCode != 200) throw AdbError('Download failed (${rs.statusCode})');
      final total = rs.contentLength;
      final sink = zip.openWrite();
      var got = 0;
      await for (final chunk in rs) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) {
          progress = got / total;
          notifyListeners();
        }
      }
      await sink.close();
      http.close();
      await extractFileToDisk(zip.path, base);
      await zip.delete();
      if (!Platform.isWindows) {
        for (final f in ['adb', 'fastboot']) {
          final path = p.join(base, 'platform-tools', f);
          if (File(path).existsSync()) await Process.run('chmod', ['755', path]);
        }
      }
    } catch (e) {
      downloadError = '$e';
    } finally {
      downloading = false;
      await refresh();
    }
  }

  // ------------------------------------------------------------------ windows and shortcuts

  /// How to start FluidLink again from a shortcut (the AppImage, if it runs from one).
  static String get exe => Platform.environment['APPIMAGE'] ?? Platform.resolvedExecutable;

  static List<String> windowArgs(Peer peer, {String? app, String? label}) => ['--mirror=${peer.id}', if (app != null) '--app=$app', if (label != null) '--title=$label'];

  /// Opens [peer]'s screen, or one of its apps, in its own window (its own FluidLink process).
  Future<void> openWindow(Peer peer, {String? app, String? label}) async {
    await Process.start(
      exe,
      windowArgs(peer, app: app, label: label),
      mode: ProcessStartMode.detached,
    );
  }

  /// Adds a shortcut to the app menu (and the desktop), so the window launches like a
  /// native app and can be pinned to the taskbar, Dock or panel. [iconPng] is the app's icon.
  Future<String> addShortcut(Peer peer, {String? app, required String label, List<int>? iconPng, bool desktop = true}) async {
    final id = 'fluidlink-${peer.id.substring(0, 8)}-${(app ?? 'screen').replaceAll(RegExp(r'[^A-Za-z0-9]'), '_')}';
    final args = windowArgs(peer, app: app, label: label);
    final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '';
    String? icon;
    if (iconPng != null) {
      final dir = Directory(p.join((await getApplicationSupportDirectory()).path, 'icons'));
      await dir.create(recursive: true);
      icon = p.join(dir.path, '$id.png');
      await File(icon).writeAsBytes(iconPng);
    }
    if (Platform.isLinux) {
      String q(String s) => '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"').replaceAll(r'$', r'\$').replaceAll('`', r'\`')}"';
      final entry =
          '[Desktop Entry]\nType=Application\nName=$label\nComment=${peer.name} through FluidLink\n'
          'Exec=${q(exe)} ${args.map(q).join(' ')}\nIcon=${icon ?? 'io.github.lin8x.fluidlink'}\nCategories=Utility;\n';
      final apps = Directory(p.join(home, '.local', 'share', 'applications'));
      await apps.create(recursive: true);
      final f = File(p.join(apps.path, '$id.desktop'));
      await f.writeAsString(entry);
      await Process.run('chmod', ['755', f.path]);
      final deskDir = Directory(p.join(home, 'Desktop'));
      if (desktop && deskDir.existsSync()) {
        final d = File(p.join(deskDir.path, '$id.desktop'));
        await d.writeAsString(entry);
        await Process.run('chmod', ['755', d.path]);
        try {
          await Process.run('gio', ['set', d.path, 'metadata::trusted', 'true']);
        } catch (_) {}
      }
      return 'Added to your app menu${desktop && deskDir.existsSync() ? ' and desktop' : ''}. Right-click it in the menu to pin it to your panel.';
    }
    if (Platform.isWindows) {
      final ico = icon == null ? null : await _pngToIco(icon);
      final start = p.join(Platform.environment['APPDATA'] ?? '', 'Microsoft', 'Windows', 'Start Menu', 'Programs', 'FluidLink');
      await Directory(start).create(recursive: true);
      final targets = [p.join(start, '$label.lnk'), if (desktop) p.join(home, 'Desktop', '$label.lnk')];
      for (final t in targets) {
        final ps =
            "\$s=(New-Object -ComObject WScript.Shell).CreateShortcut('${t.replaceAll("'", "''")}');"
            "\$s.TargetPath='${exe.replaceAll("'", "''")}';\$s.Arguments='${args.map((a) => '"$a"').join(' ').replaceAll("'", "''")}';"
            "${ico != null ? "\$s.IconLocation='${ico.replaceAll("'", "''")}';" : ''}\$s.Save()";
        await Process.run('powershell', ['-NoProfile', '-Command', ps]);
      }
      return 'Added to the Start menu${desktop ? ' and desktop' : ''}. Right-click it and choose Pin to taskbar.';
    }
    if (Platform.isMacOS) {
      // A tiny app bundle that opens FluidLink with this window's arguments.
      final appDir = Directory(p.join(home, 'Applications', 'FluidLink', '$label.app'));
      final macos = Directory(p.join(appDir.path, 'Contents', 'MacOS'));
      await macos.create(recursive: true);
      final bundle = exe.contains('.app/') ? exe.substring(0, exe.indexOf('.app/') + 4) : exe;
      final script = File(p.join(macos.path, 'run'));
      await script.writeAsString('#!/bin/sh\nexec open -n -a "${bundle.replaceAll('"', r'\"')}" --args ${args.map((a) => "'${a.replaceAll("'", "'\\''")}'").join(' ')}\n');
      await Process.run('chmod', ['755', script.path]);
      if (icon != null) {
        final res = Directory(p.join(appDir.path, 'Contents', 'Resources'));
        await res.create(recursive: true);
        await Process.run('sips', ['-s', 'format', 'icns', icon, '--out', p.join(res.path, 'icon.icns')]);
      }
      await File(p.join(appDir.path, 'Contents', 'Info.plist')).writeAsString('''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>$label</string>
<key>CFBundleIdentifier</key><string>io.github.lin8x.fluidlink.$id</string>
<key>CFBundleExecutable</key><string>run</string>
<key>CFBundleIconFile</key><string>icon</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
''');
      return 'Added to Applications › FluidLink. Drag it to the Dock to keep it there.';
    }
    return 'Shortcuts aren’t available here';
  }

  /// Windows shortcuts want .ico icons: a PNG wrapped in an ICO header works.
  Future<String> _pngToIco(String png) async {
    final bytes = await File(png).readAsBytes();
    final out = png.replaceAll(RegExp(r'\.png$'), '.ico');
    final b = BytesBuilder()
      ..add([0, 0, 1, 0, 1, 0])
      ..add([0, 0, 0, 0, 1, 0, 32, 0])
      ..add(_le32(bytes.length))
      ..add(_le32(22))
      ..add(bytes);
    await File(out).writeAsBytes(b.toBytes());
    return out;
  }

  List<int> _le32(int v) => [v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff, (v >> 24) & 0xff];
}
