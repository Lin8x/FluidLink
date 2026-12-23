import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'engine.dart';
import 'native.dart';
import 'pgp.dart';

const kRepo = 'Lin8x/FluidLink';

/// How this copy was installed, which decides how it updates.
enum InstallKind { appImage, deb, rpm, tarball, flatpak, snap, homebrew, macApp, winInstaller, winPortable, scoop, winget, apk, dev }

class Release {
  final String version;
  final String notes;
  final bool beta;
  final Map<String, String> assets; // name -> download url
  final DateTime? date;
  Release(this.version, this.notes, this.beta, this.assets, this.date);
}

/// In-app updates: checks GitHub Releases (daily with jitter by default), downloads the
/// right file, checks it against SHA256SUMS and the release key's signature, backs up the
/// settings, then hands it to the installer, or runs the package manager's own update.
class Updater extends ChangeNotifier {
  final Engine engine;
  Updater(this.engine);

  Release? available;
  String status = ''; // '' | checking | uptodate | available | downloading | verified | installing | failed
  String? error;
  double progress = 0;
  String? verifiedFile;
  String verification = ''; // shown in About

  static int compare(String a, String b) {
    List<int> parts(String v) => v.replaceFirst('v', '').split(RegExp(r'[.+-]')).take(3).map((s) => int.tryParse(s) ?? 0).toList();
    final x = parts(a), y = parts(b);
    for (var i = 0; i < 3; i++) {
      final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
      if (d != 0) return d.sign;
    }
    return 0;
  }

  InstallKind get kind {
    final exe = Platform.resolvedExecutable;
    final env = Platform.environment;
    if (Platform.isAndroid) return InstallKind.apk;
    if (kDebugMode) return InstallKind.dev;
    if (Platform.isLinux) {
      if (env['APPIMAGE'] != null) return InstallKind.appImage;
      if (env['FLATPAK_ID'] != null) return InstallKind.flatpak;
      if (env['SNAP'] != null) return InstallKind.snap;
      if (exe.startsWith('/usr/') || exe.startsWith('/opt/')) return File('/usr/bin/rpm').existsSync() && !File('/usr/bin/dpkg').existsSync() ? InstallKind.rpm : InstallKind.deb;
      return InstallKind.tarball;
    }
    if (Platform.isMacOS) return exe.contains('/Caskroom/') || exe.startsWith('/opt/homebrew') ? InstallKind.homebrew : InstallKind.macApp;
    if (Platform.isWindows) {
      final low = exe.toLowerCase();
      if (low.contains(r'\scoop\')) return InstallKind.scoop;
      if (low.contains(r'\winget\') || low.contains(r'\microsoft\winget')) return InstallKind.winget;
      if (low.contains(r'\programs\fluidlink\') || low.contains('program files')) return InstallKind.winInstaller;
      return InstallKind.winPortable;
    }
    return InstallKind.dev;
  }

  /// The release file this copy updates from.
  Future<String?> assetName() async {
    switch (kind) {
      case InstallKind.appImage:
        return 'FluidLink-Linux-x86_64.AppImage';
      case InstallKind.deb:
        return 'FluidLink-Linux-amd64.deb';
      case InstallKind.rpm:
        return 'FluidLink-Linux-x86_64.rpm';
      case InstallKind.tarball:
        return 'FluidLink-Linux-x86_64.tar.gz';
      case InstallKind.macApp:
        return 'FluidLink-macOS.dmg';
      case InstallKind.winInstaller:
        return 'FluidLink-Windows-x64-Setup.exe';
      case InstallKind.winPortable:
        return 'FluidLink-Windows-x64-Portable.zip';
      case InstallKind.apk:
        final abis = List<String>.from((await Native.map('deviceInfo'))['abis'] ?? const []);
        final abi = abis.firstWhere((a) => const ['arm64-v8a', 'armeabi-v7a', 'x86_64'].contains(a), orElse: () => 'arm64-v8a');
        return 'FluidLink-Android-$abi.apk';
      default:
        return null;
    }
  }

  /// The package manager's own update command, for installs it owns.
  List<String>? get managerCommand => switch (kind) {
        InstallKind.homebrew => ['brew', 'upgrade', '--cask', 'fluidlink'],
        InstallKind.flatpak => ['flatpak', 'update', '-y', 'io.github.lin8x.fluidlink'],
        InstallKind.snap => ['snap', 'refresh', 'fluidlink'],
        InstallKind.scoop => ['scoop', 'update', 'fluidlink'],
        InstallKind.winget => ['winget', 'upgrade', '--id', 'Lin8x.FluidLink', '-e'],
        _ => null,
      };

  /// Checks on start when it's due: daily or weekly, with up to an hour of jitter.
  Future<void> maybeCheck() async {
    final s = engine.settings;
    if (!s.checkUpdates || s.updateEvery == 'manual') return;
    final every = s.updateEvery == 'weekly' ? const Duration(days: 7) : const Duration(days: 1);
    final last = s.lastUpdateCheck;
    final jitter = Duration(minutes: Random().nextInt(60));
    if (last != null && DateTime.now().difference(last) < every + jitter) {
      // Check later in this session, once it's due (no polling: one timer).
      final wait = every + jitter - DateTime.now().difference(last);
      Timer(wait, maybeCheck);
      return;
    }
    await check();
    Timer(every + jitter, maybeCheck);
  }

  Future<void> check({bool manual = false}) async {
    status = 'checking';
    error = null;
    notifyListeners();
    try {
      final http = HttpClient()..userAgent = 'FluidLink-updater';
      final rq = await http.getUrl(Uri.parse('https://api.github.com/repos/$kRepo/releases?per_page=10'));
      rq.headers.set('accept', 'application/vnd.github+json');
      final rs = await rq.close().timeout(const Duration(seconds: 20));
      final body = await rs.transform(utf8.decoder).join();
      http.close();
      if (rs.statusCode != 200) throw HttpException('GitHub answered ${rs.statusCode}');
      final list = (jsonDecode(body) as List).cast<Map>();
      Release? best;
      for (final r in list) {
        if (r['draft'] == true) continue;
        final beta = r['prerelease'] == true;
        if (beta && !engine.settings.beta) continue;
        final v = '${r['tag_name']}'.replaceFirst('v', '');
        if (best == null || compare(v, best.version) > 0) {
          best = Release(v, '${r['body'] ?? ''}', beta, {for (final a in (r['assets'] as List).cast<Map>()) '${a['name']}': '${a['browser_download_url']}'}, DateTime.tryParse('${r['published_at']}'));
        }
      }
      engine.settings.lastUpdateCheck = DateTime.now();
      await engine.save();
      if (best != null && compare(best.version, kVersion) > 0) {
        available = best;
        status = 'available';
        if (engine.settings.autoDownload && managerCommand == null) unawaited(download());
      } else {
        available = null;
        status = 'uptodate';
      }
    } catch (e) {
      status = 'failed';
      error = 'Couldn’t check for updates: $e';
    }
    notifyListeners();
  }

  Future<List<int>> _get(String url) async {
    final http = HttpClient()..userAgent = 'FluidLink-updater';
    try {
      final rq = await http.getUrl(Uri.parse(url));
      final rs = await rq.close();
      if (rs.statusCode != 200) throw HttpException('Download failed (${rs.statusCode})');
      return [await for (final c in rs) ...c];
    } finally {
      http.close();
    }
  }

  /// Downloads the update and checks it: SHA256SUMS must be signed by the release key, and
  /// the file must match its line in it. Nothing is installed unless both pass.
  Future<void> download() async {
    final r = available;
    if (r == null) return;
    final name = await assetName();
    if (name == null || r.assets[name] == null) {
      status = 'failed';
      error = 'This kind of install updates itself another way.';
      notifyListeners();
      return;
    }
    status = 'downloading';
    progress = 0;
    notifyListeners();
    try {
      final sums = await _get(r.assets['SHA256SUMS']!);
      final asc = utf8.decode(await _get(r.assets['SHA256SUMS.asc']!));
      if (!await verifyDetached(sums, asc)) throw const FormatException('The release isn’t signed by the FluidLink release key. Not installing it.');
      final want = utf8.decode(sums).split('\n').map((l) => l.trim().split(RegExp(r'\s+\*?'))).where((f) => f.length >= 2 && f[1] == name).map((f) => f[0].toLowerCase()).firstOrNull;
      if (want == null) throw FormatException('$name isn’t listed in SHA256SUMS');
      final dir = Directory(p.join((await getTemporaryDirectory()).path, 'fluidlink-update'));
      await dir.create(recursive: true);
      final file = File(p.join(dir.path, name));
      final http = HttpClient()..userAgent = 'FluidLink-updater';
      final rs = await (await http.getUrl(Uri.parse(r.assets[name]!))).close();
      final total = rs.contentLength;
      final sink = file.openWrite();
      final hasher = AccumulatorSink<Digest>();
      final h = sha256.startChunkedConversion(hasher);
      var got = 0;
      await for (final chunk in rs) {
        sink.add(chunk);
        h.add(chunk);
        got += chunk.length;
        if (total > 0) {
          progress = got / total;
          notifyListeners();
        }
      }
      await sink.close();
      h.close();
      http.close();
      if (hasher.events.single.toString() != want) {
        await file.delete();
        throw const FormatException('The download doesn’t match its checksum. Not installing it.');
      }
      verifiedFile = file.path;
      verification = 'Matches the official FluidLink key ($kReleaseFingerprint)';
      status = 'verified';
    } catch (e) {
      status = 'failed';
      error = '$e';
    }
    notifyListeners();
  }

  /// Backs up the settings and linked devices, then installs and restarts.
  Future<void> install() async {
    final mgr = managerCommand;
    status = 'installing';
    notifyListeners();
    try {
      await _backupState();
      if (mgr != null) {
        final r = await Process.run(mgr.first, mgr.skip(1).toList(), runInShell: Platform.isWindows);
        if (r.exitCode != 0) throw ProcessException(mgr.first, mgr, '${r.stderr}', r.exitCode);
        status = 'uptodate';
        notifyListeners();
        return;
      }
      final f = verifiedFile;
      if (f == null) throw StateError('Download the update first');
      switch (kind) {
        case InstallKind.apk:
          await Native.call('installApk', {'path': f});
        case InstallKind.appImage:
          final cur = Platform.environment['APPIMAGE']!;
          final next = '$cur.new';
          await File(f).copy(next);
          await Process.run('chmod', ['755', next]);
          await File(next).rename(cur);
          await Process.start(cur, [], mode: ProcessStartMode.detached);
          exit(0);
        case InstallKind.deb:
          final r = await Process.run('pkexec', ['apt-get', 'install', '-y', f]);
          if (r.exitCode != 0) throw ProcessException('pkexec', [], '${r.stderr}', r.exitCode);
          await Process.start('fluidlink', [], mode: ProcessStartMode.detached);
          exit(0);
        case InstallKind.rpm:
          final r = await Process.run('pkexec', ['rpm', '-U', f]);
          if (r.exitCode != 0) throw ProcessException('pkexec', [], '${r.stderr}', r.exitCode);
          await Process.start('fluidlink', [], mode: ProcessStartMode.detached);
          exit(0);
        case InstallKind.tarball:
          final dir = p.dirname(Platform.resolvedExecutable);
          final r = await Process.run('tar', ['-xzf', f, '-C', dir, '--strip-components=1']);
          if (r.exitCode != 0) throw ProcessException('tar', [], '${r.stderr}', r.exitCode);
          await Process.start(Platform.resolvedExecutable, [], mode: ProcessStartMode.detached);
          exit(0);
        case InstallKind.winInstaller:
          await Process.start(f, ['/SILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/RESTARTAPPLICATIONS'], mode: ProcessStartMode.detached);
          exit(0);
        case InstallKind.macApp:
          final exe = Platform.resolvedExecutable;
          final app = exe.substring(0, exe.indexOf('.app/') + 4);
          final mount = await Process.run('hdiutil', ['attach', '-nobrowse', '-readonly', f]);
          final vol = RegExp(r'(/Volumes/[^\n]+)').firstMatch('${mount.stdout}')?.group(1)?.trim();
          if (vol == null) throw StateError('Couldn’t open the update');
          final r = await Process.run('ditto', [p.join(vol, 'FluidLink.app'), app]);
          await Process.run('hdiutil', ['detach', vol]);
          if (r.exitCode != 0) throw ProcessException('ditto', [], '${r.stderr}', r.exitCode);
          await Process.start('open', ['-n', app], mode: ProcessStartMode.detached);
          exit(0);
        default:
          throw StateError('Download it from https://github.com/$kRepo/releases and replace this copy.');
      }
    } catch (e) {
      status = 'failed';
      error = 'The update didn’t install: $e. Your settings are backed up and nothing changed.';
      notifyListeners();
    }
  }

  /// A copy of the state folder (settings, linked devices, identity) from before the update,
  /// so a failed or bad update can be rolled back by hand.
  Future<void> _backupState() async {
    final src = engine.store.dir;
    final dst = Directory('${src.path}.before-update-$kVersion');
    if (await dst.exists()) await dst.delete(recursive: true);
    await dst.create(recursive: true);
    await for (final e in src.list()) {
      if (e is File) await e.copy(p.join(dst.path, p.basename(e.path)));
    }
  }
}

class AccumulatorSink<T> implements Sink<T> {
  final events = <T>[];
  @override
  void add(T event) => events.add(event);
  @override
  void close() {}
}
