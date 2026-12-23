import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// One Android device adb can see.
class AdbDevice {
  final String serial;
  final String state; // device | unauthorized | offline
  final String model;
  AdbDevice(this.serial, this.state, this.model);
  bool get ready => state == 'device';
  bool get wireless => serial.contains(':') || serial.contains('._adb-tls-connect.');
  String get ip => serial.contains(':') ? serial.split(':').first : '';
}

class AdbError implements Exception {
  final String message;
  AdbError(this.message);
  @override
  String toString() => message;
}

/// The Android Debug Bridge. Screen mirroring and phone app windows go through it, over a
/// USB cable or wireless debugging. FluidLink uses an adb that's already installed, or the
/// official Android platform tools it downloads into its own folder.
class Adb {
  static String? _path;
  static String? override;

  /// Turned on by tests, so no real adb runs.
  static bool disabled = false;

  static Future<String?> find() async {
    if (disabled) return null;
    if (override != null && File(override!).existsSync()) return override;
    if (_path != null && File(_path!).existsSync()) return _path;
    final exe = Platform.isWindows ? 'adb.exe' : 'adb';
    final dirs = <String>[
      p.join(await _support(), 'platform-tools'),
      for (final v in ['ANDROID_HOME', 'ANDROID_SDK_ROOT'])
        if (Platform.environment[v] != null) p.join(Platform.environment[v]!, 'platform-tools'),
      if (Platform.isLinux) ...[p.join(_home, 'Android', 'Sdk', 'platform-tools'), '/usr/bin', '/usr/local/bin', '/usr/lib/android-sdk/platform-tools'],
      if (Platform.isMacOS) ...[p.join(_home, 'Library', 'Android', 'sdk', 'platform-tools'), '/opt/homebrew/bin', '/usr/local/bin'],
      if (Platform.isWindows) ...[p.join(Platform.environment['LOCALAPPDATA'] ?? '', 'Android', 'Sdk', 'platform-tools')],
      ...(Platform.environment['PATH'] ?? '').split(Platform.isWindows ? ';' : ':'),
    ];
    for (final d in dirs) {
      if (d.isEmpty) continue;
      final f = File(p.join(d, exe));
      if (f.existsSync()) return _path = f.path;
    }
    return null;
  }

  static Future<String> _support() async {
    try {
      return (await getApplicationSupportDirectory()).path;
    } catch (_) {
      return '';
    }
  }

  static String get _home => Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '';

  static Future<ProcessResult> run(List<String> args, {String? serial, Duration timeout = const Duration(seconds: 20)}) async {
    final adb = await find();
    if (adb == null) throw AdbError('Android platform tools aren’t installed yet');
    final r = await Process.run(
      adb,
      [
        if (serial != null) ...['-s', serial],
        ...args,
      ],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    ).timeout(timeout);
    return r;
  }

  static Future<String> out(List<String> args, {String? serial, Duration timeout = const Duration(seconds: 20)}) async {
    final r = await run(args, serial: serial, timeout: timeout);
    if (r.exitCode != 0) throw AdbError('${r.stderr}'.trim().isEmpty ? '${r.stdout}'.trim() : '${r.stderr}'.trim());
    return '${r.stdout}';
  }

  static Future<Process> start(List<String> args, {String? serial}) async {
    final adb = await find();
    if (adb == null) throw AdbError('Android platform tools aren’t installed yet');
    return Process.start(adb, [
      if (serial != null) ...['-s', serial],
      ...args,
    ]);
  }

  static Future<List<AdbDevice>> devices() async {
    if (await find() == null) return [];
    try {
      final o = await out(['devices', '-l'], timeout: const Duration(seconds: 8));
      return parseDevices(o);
    } catch (_) {
      return [];
    }
  }

  static List<AdbDevice> parseDevices(String o) {
    final list = <AdbDevice>[];
    for (final line in const LineSplitter().convert(o).skip(1)) {
      final f = line.trim().split(RegExp(r'\s+'));
      if (f.length < 2) continue;
      final model = RegExp(r'model:(\S+)').firstMatch(line)?.group(1)?.replaceAll('_', ' ') ?? '';
      list.add(AdbDevice(f[0], f[1], model));
    }
    return list;
  }

  /// Pairs with a phone's "Wireless debugging › Pair device with pairing code" screen.
  static Future<void> pair(String hostPort, String code) async {
    final o = await out(['pair', hostPort.trim(), code.trim()], timeout: const Duration(seconds: 30));
    if (!o.toLowerCase().contains('success')) throw AdbError(o.trim().isEmpty ? 'Pairing failed' : o.trim());
  }

  static Future<void> connect(String hostPort) async {
    final o = await out(['connect', hostPort.trim()], timeout: const Duration(seconds: 20));
    if (!o.contains('connected')) throw AdbError(o.trim());
  }

  /// Wireless debugging services announced nearby (`adb mdns services`): ip:port to connect to.
  static Future<List<String>> wirelessNearby() async {
    try {
      final o = await out(['mdns', 'services'], timeout: const Duration(seconds: 8));
      return [
        for (final line in const LineSplitter().convert(o))
          if (line.contains('_adb-tls-connect')) ?RegExp(r'(\d+\.\d+\.\d+\.\d+:\d+)').firstMatch(line)?.group(1),
      ];
    } catch (_) {
      return [];
    }
  }

  static Future<String> prop(String serial, String name) async => (await out(['shell', 'getprop', name], serial: serial)).trim();

  /// A free local port forwarded to [remote] on the device.
  static Future<int> forward(String serial, String remote) async {
    final o = await out(['forward', 'tcp:0', remote], serial: serial);
    final port = int.tryParse(o.trim());
    if (port == null) throw AdbError('Couldn’t open a tunnel to the phone');
    return port;
  }

  static Future<void> unforward(String serial, int port) async {
    try {
      await run(['forward', '--remove', 'tcp:$port'], serial: serial);
    } catch (_) {}
  }

  /// Where the official platform tools download from (Google).
  static String get toolsUrl {
    final os = Platform.isWindows
        ? 'windows'
        : Platform.isMacOS
        ? 'darwin'
        : 'linux';
    return 'https://dl.google.com/android/repository/platform-tools-latest-$os.zip';
  }
}
