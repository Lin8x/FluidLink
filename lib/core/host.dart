import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:path/path.dart' as p;

import 'clip.dart';
import 'native.dart';
import 'pc_screen.dart';
import 'ring_notice.dart';
import 'screen_host.dart';
import 'server.dart';
import 'store.dart';
import 'util.dart';

/// What this device shares with the computers and phones linked to it: its files, photos,
/// notifications, texts, clipboard and a few tools. Every route checks the linked device's
/// permissions first ([Perms]); Android does the system parts through [Native].
class Host {
  final Store store;
  final EventLog events = EventLog();
  final String Function(Req r) peerOf;
  String root = '';
  final Map<String, Map> _notifs = {};
  String _clip = '';
  bool _ringing = false;
  Process? _ringProc;

  /// A linked device sent its clipboard: returns whether it was applied (see Engine.remoteClip).
  bool Function(Peer from, ClipItem item, {required bool auto})? onRemoteClip;

  /// This device's address away from home, when it is a meeting point.
  String? Function()? remoteAddress;

  /// Its addresses on this network and any VPN, so linked devices can find it there later.
  Future<List<String>> Function()? addresses;

  /// This phone's screen, shared with one linked device at a time.
  late final ScreenHost screen = ScreenHost(this);

  /// This computer's screen, the same way.
  late PcScreen pc = PcScreen(this);

  Host(this.store, this.peerOf);

  Perms _perms(Req r) => store.peers[peerOf(r)]?.perms ?? Perms(photos: false, files: false, notifications: false, messages: false, clipboard: false, tools: false);
  void _need(Req r, String cap) {
    if (!_perms(r).allows(cap)) throw HttpError(403, 'This ${Platform.isAndroid ? 'phone' : 'device'} doesn’t share its ${cap == 'tools' ? 'tools' : cap} with you. Turn it on in FluidLink there.');
  }

  /// The capabilities this device offers, for the other side's navigation.
  List<String> get caps => [
    'files',
    'photos',
    'clipboard',
    'tools',
    if (Platform.isAndroid) ...['notifications', 'messages', 'apps', 'screen', 'screenShare'],
    if (!Platform.isAndroid && pc.available) 'pcScreen',
  ];

  Future<void> init() async {
    root = Platform.isAndroid ? (await Native.call<String>('storageRoot') ?? '/storage/emulated/0') : homeDir;
    Native.events.listen(_onNative);
    if (Platform.isAndroid) {
      for (final n in await Native.list('notifs').catchError((_) => <Map>[])) {
        _notifs['${n['key']}'] = n;
      }
    }
  }

  void _onNative(Map e) {
    switch (e['type']) {
      case 'notif':
        _notifs['${e['key']}'] = e;
        events.add('notif', e);
      case 'notifGone':
        _notifs.remove('${e['key']}');
        events.add('notifGone', {'key': e['key']});
      case 'sms':
        events.add('sms', e);
      case 'photo':
        events.add('photo', e);
      case 'battery':
        events.add('battery', e);
      case 'screen':
        screen.onNative(e);
      case 'ring':
        ringStopped();
      case 'sendClip':
        onSendClip?.call(e);
    }
  }

  /// The phone's "Send clipboard" (notification, tile or share sheet) with what it read.
  void Function(Map e)? onSendClip;

  // ------------------------------------------------------------------ routes

  void mount(Server s) {
    s.route('GET', '/v1/status', (r) async => JsonRes(await status()));
    s.route('GET', '/v1/events', (r) async {
      final after = int.tryParse(r.q['after'] ?? '') ?? 0;
      final perms = _perms(r);
      final list = await events.since(after);
      final me = peerOf(r);
      bool ok(Map e) =>
          (e['for'] == null || e['for'] == me) &&
          switch (e['type']) {
            'notif' || 'notifGone' => perms.notifications && store.settings.mirrorNotifications && !perms.mutedApps.contains(e['pkg']),
            'sms' => perms.messages,
            'photo' => perms.photos,
            _ => true,
          };
      return JsonRes({'last': events.last, 'events': list.where(ok).toList()});
    });

    // Files
    s.route('GET', '/v1/fs/list', (r) async {
      _need(r, 'files');
      return JsonRes(await listDir(r.q['path'] ?? '', hidden: r.q['hidden'] == '1'));
    });
    s.route('GET', '/v1/fs/read', (r) async {
      _need(r, 'files');
      final f = File(resolve(r.q['path'] ?? ''));
      return FileRes(f.path, name: p.basename(f.path));
    });
    s.route('PUT', '/v1/fs/write', (r) async {
      _need(r, 'files');
      final path = resolve(r.q['path'] ?? '');
      final overwrite = r.q['overwrite'] == '1';
      final dest = overwrite ? path : await freeName(path);
      final part = File('$dest.fluidlink-part');
      await part.parent.create(recursive: true);
      final sink = part.openWrite();
      try {
        await sink.addStream(r.raw);
        await sink.close();
      } catch (e) {
        await sink.close();
        await part.delete().catchError((_) => part);
        rethrow;
      }
      await part.rename(dest);
      final mt = int.tryParse(r.q['mtime'] ?? '');
      if (mt != null) await File(dest).setLastModified(DateTime.fromMillisecondsSinceEpoch(mt)).catchError((_) {});
      unawaited(Native.call('scan', {'path': dest}).catchError((_) => null));
      return JsonRes({'path': relative(dest)});
    });
    s.route('POST', '/v1/fs/op', (r) async {
      _need(r, 'files');
      return JsonRes(await fileOp(await r.json()));
    });

    // Photos
    s.route('GET', '/v1/photos', (r) async {
      _need(r, 'photos');
      return JsonRes(await photos(int.tryParse(r.q['offset'] ?? '') ?? 0, int.tryParse(r.q['limit'] ?? '') ?? 200));
    });
    s.route('GET', '/v1/photos/thumb', (r) async {
      _need(r, 'photos');
      final size = (int.tryParse(r.q['size'] ?? '') ?? 256).clamp(64, 1024);
      final bytes = await thumb(r.q['id'] ?? '', r.q['path'] ?? '', size);
      if (bytes == null) throw HttpError(404, 'No picture');
      return BytesRes(bytes, Platform.isAndroid ? 'image/jpeg' : 'image/png');
    });
    s.route('GET', '/v1/photos/full', (r) async {
      _need(r, 'photos');
      final f = resolve(r.q['path'] ?? '');
      return FileRes(f, name: p.basename(f));
    });
    s.route('POST', '/v1/photos/delete', (r) async {
      _need(r, 'photos');
      final b = await r.json();
      final moved = <Map>[];
      for (final rel in List<String>.from(b['paths'] ?? const [])) {
        moved.add(await _toTrash(rel));
      }
      events.add('photo', {'deleted': true});
      return JsonRes({'trashed': moved});
    });
    s.route('POST', '/v1/photos/restore', (r) async {
      _need(r, 'photos');
      final b = await r.json();
      for (final t in List<Map>.from(b['trashed'] ?? const [])) {
        final from = File(resolve('${t['trash']}')), to = resolve('${t['path']}');
        if (await from.exists()) {
          await File(to).parent.create(recursive: true);
          await from.rename(await freeName(to));
          unawaited(Native.call('scan', {'path': to}).catchError((_) => null));
        }
      }
      events.add('photo', {'restored': true});
      return const JsonRes({'ok': true});
    });

    // Notifications
    s.route('GET', '/v1/notifs', (r) async {
      _need(r, 'notifications');
      if (!store.settings.mirrorNotifications) return const JsonRes({'items': [], 'access': true});
      final muted = _perms(r).mutedApps;
      final access = Platform.isAndroid ? await Native.call<bool>('notifAccess') ?? false : false;
      return JsonRes({'access': access, 'items': _notifs.values.where((n) => !muted.contains(n['pkg'])).toList()});
    });
    s.route('POST', '/v1/notifs/reply', (r) async {
      _need(r, 'notifications');
      final b = await r.json();
      await Native.call('notifReply', {'key': b['key'], 'text': b['text']});
      return const JsonRes({'ok': true});
    });
    s.route('POST', '/v1/notifs/dismiss', (r) async {
      _need(r, 'notifications');
      final b = await r.json();
      await Native.call('notifDismiss', {'key': b['key']});
      _notifs.remove('${b['key']}');
      return const JsonRes({'ok': true});
    });
    s.route('GET', '/v1/appicon', (r) async {
      final bytes = await Native.call<List<int>>('appIcon', {'pkg': r.q['pkg']});
      if (bytes == null) throw HttpError(404, 'No icon');
      return BytesRes(bytes, 'image/png');
    });
    s.route('GET', '/v1/apps', (r) async => JsonRes(await Native.list('apps')));

    // Messages
    s.route('GET', '/v1/sms/threads', (r) async {
      _need(r, 'messages');
      return JsonRes(await Native.map('smsThreads'));
    });
    s.route('GET', '/v1/sms/thread', (r) async {
      _need(r, 'messages');
      return JsonRes(await Native.list('smsMessages', {'thread': r.q['id'], 'address': r.q['address']}));
    });
    s.route('POST', '/v1/sms/send', (r) async {
      _need(r, 'messages');
      final b = await r.json();
      final to = '${b['to'] ?? ''}'.trim(), text = '${b['text'] ?? ''}';
      if (to.isEmpty || text.trim().isEmpty) throw HttpError(400, 'Add a number and a message');
      await Native.call('smsSend', {'to': to, 'text': text});
      return const JsonRes({'ok': true});
    });

    screen.mount(s);
    pc.mount(s);

    // Clipboard
    s.route('GET', '/v1/clip', (r) async {
      _need(r, 'clipboard');
      return JsonRes({'text': await localClip()});
    });
    s.route('POST', '/v1/clip', (r) async {
      _need(r, 'clipboard');
      final b = await r.json();
      final peer = store.peers[peerOf(r)]!;
      final item = ClipItem.fromJson(b, from: peer.name);
      if (item.size > (item.png != null ? kClipMaxPicture : kClipMaxText)) throw HttpError(413, 'That’s too big to put on the clipboard');
      if (item.text != null) _clip = item.text!;
      final applied = onRemoteClip?.call(peer, item, auto: b['auto'] == true) ?? false;
      return JsonRes({'ok': true, 'applied': applied});
    });

    // Tools
    s.route('POST', '/v1/ring', (r) async {
      _need(r, 'tools');
      final me = peerOf(r);
      final notice = await ring((await r.json())['on'] != false, by: me);
      return JsonRes({'ringing': _ringing, 'notice': notice});
    });
    s.route('POST', '/v1/open', (r) async {
      _need(r, 'tools');
      final url = '${(await r.json())['url'] ?? ''}';
      final u = Uri.tryParse(url);
      if (u == null || !(u.isScheme('http') || u.isScheme('https'))) throw HttpError(400, 'Only web links can be sent');
      await openUrl(url);
      return const JsonRes({'ok': true});
    });
    s.route('GET', '/v1/media', (r) async {
      _need(r, 'tools');
      return JsonRes(await Native.map('nowPlaying'));
    });
    s.route('POST', '/v1/media', (r) async {
      _need(r, 'tools');
      await Native.call('media', {'action': '${(await r.json())['action']}'});
      return JsonRes(await Native.map('nowPlaying'));
    });
  }

  // ------------------------------------------------------------------ status

  Future<Map> status() async {
    final bat = Platform.isAndroid ? await Native.map('battery') : await _desktopBattery();
    return {
      'name': store.settings.deviceName,
      'caps': caps,
      'battery': bat,
      'free': await freeSpace(root),
      'events': events.last,
      'remote': remoteAddress?.call(),
      'addresses': await addresses?.call() ?? const [],
      if (Platform.isAndroid) ...await Native.map('deviceInfo'),
    };
  }

  Future<Map> _desktopBattery() async {
    if (!Platform.isLinux) return {};
    try {
      final d = Directory('/sys/class/power_supply');
      await for (final e in d.list()) {
        final cap = File('${e.path}/capacity');
        if (await cap.exists()) {
          final st = await File('${e.path}/status').readAsString().catchError((_) => '');
          return {'level': int.tryParse((await cap.readAsString()).trim()), 'charging': st.trim() == 'Charging' || st.trim() == 'Full'};
        }
      }
    } catch (_) {}
    return {};
  }

  // ------------------------------------------------------------------ files

  /// A path under this device's shared root. Refuses anything that climbs out of it.
  String resolve(String rel) {
    final clean = p.normalize(p.join(root, rel.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '')));
    if (clean != root && !p.isWithin(root, clean)) throw HttpError(403, 'That folder isn’t shared');
    return clean;
  }

  String relative(String abs) => p.relative(abs, from: root).replaceAll('\\', '/');

  Future<Map> listDir(String rel, {bool hidden = false}) async {
    final dir = Directory(resolve(rel));
    final items = <Map>[];
    await for (final e in dir.list(followLinks: false)) {
      final name = p.basename(e.path);
      if (!hidden && name.startsWith('.')) continue;
      try {
        final st = await e.stat();
        final isDir = st.type == FileSystemEntityType.directory;
        items.add({'name': name, 'dir': isDir, 'size': isDir ? 0 : st.size, 'mtime': st.modified.millisecondsSinceEpoch});
      } catch (_) {}
    }
    items.sort((a, b) => a['dir'] != b['dir'] ? (a['dir'] == true ? -1 : 1) : '${a['name']}'.toLowerCase().compareTo('${b['name']}'.toLowerCase()));
    return {'path': relative(dir.path) == '.' ? '' : relative(dir.path), 'items': items, 'free': await freeSpace(dir.path)};
  }

  Future<Map> fileOp(Map b) async {
    final op = '${b['op']}';
    final paths = List<String>.from(b['paths'] ?? const []);
    final done = <Map>[];
    switch (op) {
      case 'mkdir':
        final d = await freeName(resolve('${b['path']}'));
        await Directory(d).create(recursive: true);
        return {'path': relative(d)};
      case 'rename':
        final from = resolve('${b['path']}');
        final name = safeRel('${b['name']}').split('/').last;
        if (name.isEmpty) throw HttpError(400, 'Type a name');
        final to = p.join(p.dirname(from), name);
        if (await FileSystemEntity.type(to) != FileSystemEntityType.notFound) throw HttpError(409, '“$name” is already there');
        await _entity(from).rename(to);
        _scanBoth(from, to);
        return {'path': relative(to)};
      case 'move':
      case 'copy':
        final dest = resolve('${b['to']}');
        for (final rel in paths) {
          final from = resolve(rel);
          final to = await freeName(p.join(dest, p.basename(from)));
          if (op == 'move') {
            try {
              await _entity(from).rename(to);
            } on FileSystemException {
              await _copy(from, to);
              await _entity(from).delete(recursive: true);
            }
            _scanBoth(from, to);
          } else {
            await _copy(from, to);
            unawaited(Native.call('scan', {'path': to}).catchError((_) => null));
          }
          done.add({'from': rel, 'to': relative(to)});
        }
        return {'done': done};
      case 'delete':
        for (final rel in paths) {
          done.add(await _toTrash(rel));
        }
        return {'trashed': done};
      case 'restore':
        for (final t in List<Map>.from(b['trashed'] ?? const [])) {
          final from = resolve('${t['trash']}');
          final to = await freeName(resolve('${t['path']}'));
          await File(to).parent.create(recursive: true);
          await _entity(from).rename(to);
          unawaited(Native.call('scan', {'path': to}).catchError((_) => null));
        }
        return {'ok': true};
    }
    throw HttpError(400, 'Unknown action');
  }

  FileSystemEntity _entity(String path) => FileSystemEntity.isDirectorySync(path) ? Directory(path) : File(path);

  void _scanBoth(String a, String b) {
    unawaited(Native.call('scan', {'path': a}).catchError((_) => null));
    unawaited(Native.call('scan', {'path': b}).catchError((_) => null));
  }

  Future<void> _copy(String from, String to) async {
    if (FileSystemEntity.isDirectorySync(from)) {
      await Directory(to).create(recursive: true);
      await for (final e in Directory(from).list(followLinks: false)) {
        await _copy(e.path, p.join(to, p.basename(e.path)));
      }
    } else {
      await File(from).copy(to);
    }
  }

  /// Deletes go to FluidLink's own trash on this device first, so Undo can bring them back.
  /// Anything in it older than 30 days is removed for good.
  Future<Map> _toTrash(String rel) async {
    final from = resolve(rel);
    final trash = Directory(p.join(root, '.FluidLink Trash', DateTime.now().millisecondsSinceEpoch.toString()));
    await trash.create(recursive: true);
    final to = p.join(trash.path, p.basename(from));
    await _entity(from).rename(to);
    unawaited(Native.call('scan', {'path': from}).catchError((_) => null));
    unawaited(_emptyOldTrash());
    return {'path': rel, 'trash': relative(to)};
  }

  Future<void> _emptyOldTrash() async {
    final t = Directory(p.join(root, '.FluidLink Trash'));
    if (!await t.exists()) return;
    final cut = DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch;
    await for (final e in t.list()) {
      final ms = int.tryParse(p.basename(e.path));
      if (ms != null && ms < cut) await e.delete(recursive: true).catchError((_) => e);
    }
  }

  // ------------------------------------------------------------------ photos

  List<Map>? _deskPhotos;
  DateTime? _deskPhotosAt;

  Future<Map> photos(int offset, int limit) async {
    if (Platform.isAndroid) {
      final m = await Native.map('photos', {'offset': offset, 'limit': limit});
      final items = [
        for (final it in (m['items'] as List? ?? const [])) {...Map.from(it as Map), 'path': relative('${it['path']}')},
      ];
      return {'total': m['total'] ?? items.length, 'items': items};
    }
    // Computers share the pictures in their Pictures folder.
    if (_deskPhotos == null || DateTime.now().difference(_deskPhotosAt!) > const Duration(minutes: 1)) {
      final list = <Map>[];
      final base = Directory(p.join(homeDir, 'Pictures'));
      if (await base.exists()) {
        await for (final e in base.list(recursive: true, followLinks: false)) {
          if (e is! File) continue;
          final k = kindOf(e.path);
          if (k != FileKind.image && k != FileKind.video) continue;
          if (p.split(relative(e.path)).any((s) => s.startsWith('.'))) continue;
          final st = await e.stat();
          list.add({'id': '', 'name': p.basename(e.path), 'path': relative(e.path), 'date': st.modified.millisecondsSinceEpoch, 'size': st.size, 'video': k == FileKind.video});
          if (list.length > 20000) break;
        }
      }
      list.sort((a, b) => (b['date'] as int).compareTo(a['date'] as int));
      _deskPhotos = list;
      _deskPhotosAt = DateTime.now();
    }
    final all = _deskPhotos!;
    return {'total': all.length, 'items': all.skip(offset).take(limit).toList()};
  }

  Future<List<int>?> thumb(String id, String rel, int size) async {
    if (Platform.isAndroid) return Native.call<List<int>>('thumb', {'id': id, 'size': size});
    final path = resolve(rel);
    if (kindOf(path) != FileKind.image) return null;
    try {
      final codec = await ui.instantiateImageCodec(await File(path).readAsBytes(), targetWidth: size);
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      return data?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------------ clipboard, ring, links

  Future<String> localClip() async {
    if (Platform.isAndroid) return await Native.call<String>('getClip') ?? _clip;
    return _clip;
  }

  /// For tests: no sound.
  bool mute = false;

  /// The linked device that rings this one now.
  String? _ringBy;

  /// Rings this device for the linked device [by]. False when this device hides the notification
  /// that says so and stops it.
  Future<bool> ring(bool on, {String? by}) async {
    final before = _ringBy;
    // Someone else rings it now, or stopped it: the first one's window closes.
    if (_ringing && before != null && before != by) events.add('ring', {'for': before, 'on': false});
    _ringing = on;
    _ringBy = on ? by : null;
    if (Platform.isAndroid) {
      final m = await Native.map('ring', {'on': on, 'name': store.peers[by]?.name ?? 'Your computer'});
      return m['notice'] != false;
    }
    _quiet();
    if (!on) {
      unawaited(_notice.hide());
      return true;
    }
    if (mute) return true;
    // Computers: the system's alert sound, over and over. Stops by itself after a minute.
    _ringEnd = Timer(const Duration(minutes: 1), ringStopped);
    final seen = await _notice.show(store.peers[by]?.name ?? 'Another device', ringStopped);
    if (!_ringing) return seen; // stopped already
    try {
      final Process proc;
      if (Platform.isMacOS) {
        proc = await Process.start('sh', ['-c', r'for i in $(seq 60); do afplay /System/Library/Sounds/Glass.aiff; done']);
      } else if (Platform.isLinux) {
        proc = await Process.start('sh', [
          '-c',
          r'for i in $(seq 60); do canberra-gtk-play -i phone-incoming-call 2>/dev/null || paplay /usr/share/sounds/freedesktop/stereo/complete.oga 2>/dev/null || printf "\a"; sleep 1; done',
        ]);
      } else {
        proc = await Process.start('powershell', ['-NoProfile', '-Command', r'1..60 | % { [System.Media.SystemSounds]::Exclamation.Play(); Start-Sleep 1 }']);
      }
      if (!_ringing || _ringProc != null) {
        proc.kill(); // stopped, or rung again, while it started
      } else {
        _ringProc = proc;
      }
    } catch (_) {}
    return seen;
  }

  final _notice = RingNotice();
  Timer? _ringEnd;

  void _quiet() {
    _ringEnd?.cancel();
    _ringEnd = null;
    _ringProc?.kill();
    _ringProc = null;
  }

  /// Stopped on this device, or by itself after a minute.
  void ringStopped() {
    if (!_ringing) return;
    _ringing = false;
    if (!Platform.isAndroid) {
      _quiet();
      unawaited(_notice.hide());
    }
    events.add('ring', {'for': _ringBy, 'on': false});
    _ringBy = null;
  }

  Future<void> openUrl(String url) async {
    if (Platform.isAndroid) {
      await Native.call('openUrl', {'url': url});
    } else if (Platform.isMacOS) {
      await Process.run('open', [url]);
    } else if (Platform.isWindows) {
      await Process.run('rundll32', ['url.dll,FileProtocolHandler', url]);
    } else {
      await Process.run('xdg-open', [url]);
    }
  }
}

/// A name that isn't taken yet: "Photo.jpg", then "Photo (2).jpg", "Photo (3).jpg".
Future<String> freeName(String path) async {
  if (await FileSystemEntity.type(path) == FileSystemEntityType.notFound) return path;
  final dir = p.dirname(path), ext = p.extension(path), base = p.basenameWithoutExtension(path);
  for (var i = 2; i < 10000; i++) {
    final c = p.join(dir, '$base ($i)$ext');
    if (await FileSystemEntity.type(c) == FileSystemEntityType.notFound) return c;
  }
  return p.join(dir, '$base ${randomId(3)}$ext');
}

String get homeDir => Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? Directory.current.path;

/// Free bytes on the drive holding [path], or -1 when it can't be told.
Future<int> freeSpace(String path) async {
  try {
    if (Platform.isAndroid) return await Native.call<int>('freeSpace', {'path': path}) ?? -1;
    if (Platform.isWindows) {
      final drive = p.rootPrefix(path).replaceAll('\\', '');
      final r = await Process.run('powershell', ['-NoProfile', '-Command', "(Get-PSDrive ${drive.replaceAll(':', '')}).Free"]);
      return int.tryParse('${r.stdout}'.trim()) ?? -1;
    }
    final r = await Process.run('df', ['-Pk', path]);
    final line = const LineSplitter().convert('${r.stdout}').skip(1).firstOrNull;
    final f = line?.split(RegExp(r'\s+'));
    return f == null || f.length < 4 ? -1 : (int.tryParse(f[3]) ?? -1) * 1024;
  } catch (_) {
    return -1;
  }
}
