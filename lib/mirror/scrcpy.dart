import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'adb.dart';
import 'h264.dart';

/// The scrcpy server version bundled in `assets/scrcpy/scrcpy-server` (Apache-2.0,
/// https://github.com/Genymobile/scrcpy). The version string must match exactly.
const kScrcpyVersion = '5.2';

/// What one mirror shows: the phone's own screen, or a new virtual screen with one app on it
/// (Android 10 and later), so the phone stays free while the app runs in a window here.
class MirrorTarget {
  final String? app; // package name, null for the whole screen
  final int width, height, dpi; // for a virtual screen
  const MirrorTarget.screen() : app = null, width = 0, height = 0, dpi = 0;
  const MirrorTarget.app(this.app, {this.width = 1080, this.height = 1920, this.dpi = 400});
  bool get virtual => app != null;
}

/// Android key codes used by the controls and the keyboard.
abstract final class AKey {
  static const home = 3, back = 4, call = 5, endCall = 6, dpadUp = 19, dpadDown = 20, dpadLeft = 21, dpadRight = 22;
  static const volUp = 24, volDown = 25, power = 26, tab = 61, space = 62, enter = 66, del = 67, menu = 82;
  static const pageUp = 92, pageDown = 93, escape = 111, forwardDel = 112, moveHome = 122, moveEnd = 123, appSwitch = 187;
  static const mediaPlayPause = 85, mediaNext = 87, mediaPrev = 88;
  static const metaShift = 0x1 | 0x40, metaAlt = 0x2 | 0x10, metaCtrl = 0x1000 | 0x2000, metaMeta = 0x10000 | 0x20000;
}

/// A running scrcpy session with one device: the H.264 video comes in on one socket and is
/// handed to the video player through a local port; input goes out on the control socket.
class MirrorSession extends ChangeNotifier {
  final String serial;
  final MirrorTarget target;
  final int maxSize;
  final int bitRate;
  final int maxFps;
  final bool stayAwake;
  final bool screenOff;

  Process? _server;
  Socket? _video, _control;
  ServerSocket? _relay;
  final _players = <Socket>{};
  int? _fwdPort;
  final _scid = Random.secure().nextInt(0x7fffffff);
  String status = 'starting'; // starting | live | ended | failed
  String? error;
  final List<String> _log = [];

  /// The URL the video player opens (raw H.264 from the phone).
  String? videoUrl;

  /// Size of the video frames, from the player. Touches are sent in these coordinates.
  int videoW = 0, videoH = 0;

  /// Whether clicks and keys reach the device. Always, over adb.
  bool get canControl => true;

  /// Uses scrcpy over adb, which can also turn the screen off and rotate it.
  bool get overAdb => true;

  /// The person has to allow it on the device first.
  bool waiting = false;

  /// Text the phone copied (sent from the phone's clipboard).
  void Function(String text)? onPhoneClipboard;

  final _tail = H264Tail();
  final _packets = ScrcpyPackets();
  int bytesIn = 0;

  MirrorSession({required this.serial, this.target = const MirrorTarget.screen(), this.maxSize = 1920, this.bitRate = 8000000, this.maxFps = 60, this.stayAwake = true, this.screenOff = false});

  static Future<String> _serverJar() async {
    String base;
    try {
      base = (await getApplicationSupportDirectory()).path;
    } catch (_) {
      base = Directory.systemTemp.path; // tests and unusual systems
    }
    final dir = Directory(p.join(base, 'fluidlink-scrcpy'));
    await dir.create(recursive: true);
    final f = File(p.join(dir.path, 'scrcpy-server-$kScrcpyVersion'));
    if (!await f.exists() || await f.length() == 0) {
      final data = await rootBundle.load('assets/scrcpy/scrcpy-server');
      await f.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
    }
    return f.path;
  }

  /// The scrcpy server options for this session.
  List<String> serverArgs() => [
    'scid=${_scid.toRadixString(16).padLeft(8, '0')}',
    'log_level=info',
    'audio=false',
    'video_codec=h264',
    'max_size=$maxSize',
    'video_bit_rate=$bitRate',
    'max_fps=$maxFps',
    'tunnel_forward=true',
    'control=true',
    'cleanup=true',
    'clipboard_autosync=true',
    if (stayAwake) 'stay_awake=true',
    if (target.virtual) ...['new_display=${target.width}x${target.height}/${target.dpi}', 'vd_destroy_content=true', 'flex_display=true'],
    // No navigation bar and launcher there: they can upset the phone's own (its swipe up for
    // recent apps stops working). And no keyboard on the phone while typing here.
    if (target.virtual) ...['vd_system_decorations=false', 'display_ime_policy=hide'],
    'raw_stream=true',
    'send_dummy_byte=true',
    'send_frame_meta=true',
  ];

  Future<void> start() async {
    try {
      final jar = await _serverJar();
      const remote = '/data/local/tmp/fluidlink-scrcpy.jar';
      await Adb.out(['push', jar, remote], serial: serial, timeout: const Duration(seconds: 60));
      final name = 'scrcpy_${_scid.toRadixString(16).padLeft(8, '0')}';
      _fwdPort = await Adb.forward(serial, 'localabstract:$name');
      _server = await Adb.start(['shell', 'CLASSPATH=$remote', 'app_process', '/', 'com.genymobile.scrcpy.Server', kScrcpyVersion, ...serverArgs()], serial: serial);
      _server!.stdout.transform(utf8.decoder).listen(_onLog);
      _server!.stderr.transform(utf8.decoder).listen(_onLog);
      unawaited(
        _server!.exitCode.then((code) {
          if (status != 'ended') {
            status = status == 'live' ? 'ended' : 'failed';
            error ??= _log.where((l) => l.contains('ERROR') || l.contains('Exception')).lastOrNull ?? (code == 0 ? null : 'The phone stopped sharing its screen');
            notifyListeners();
          }
        }),
      );

      // adb accepts the connection even before the server listens; the server's first byte
      // says it's really there.
      final until = DateTime.now().add(const Duration(seconds: 12));
      while (_video == null) {
        if (DateTime.now().isAfter(until) || status == 'failed') throw AdbError(error ?? 'The phone didn’t start sharing its screen');
        final s = await Socket.connect('127.0.0.1', _fwdPort!);
        final first = Completer<Uint8List?>();
        final buf = BytesBuilder();
        late StreamSubscription<Uint8List> sub;
        sub = s.listen(
          (d) {
            if (!first.isCompleted) {
              first.complete(d);
            } else {
              buf.add(d);
            }
          },
          onDone: () {
            if (!first.isCompleted) first.complete(null);
          },
          onError: (_) {
            if (!first.isCompleted) first.complete(null);
          },
        );
        final d = await first.future.timeout(const Duration(seconds: 2), onTimeout: () => null);
        if (d == null || d.isEmpty) {
          await sub.cancel();
          s.destroy();
          await Future.delayed(const Duration(milliseconds: 150));
          continue;
        }
        _video = s;
        // The dummy byte, then any video already sent.
        _videoSub = sub;
        void take(Uint8List d) {
          final v = _packets.add(d);
          if (v.isNotEmpty) onVideo(v);
        }

        take(d.sublist(1));
        take(buf.takeBytes());
        sub.onData(take);
        sub.onDone(_onVideoDone);
      }
      _control = await Socket.connect('127.0.0.1', _fwdPort!);
      _control!.setOption(SocketOption.tcpNoDelay, true);
      _control!.listen(_onDeviceMessage, onDone: () {}, onError: (_) {});

      await openPlayer();
      status = 'live';
      if (target.app != null) unawaited(_openApp(target.app!));
      if (screenOff) setScreenPower(false);
      notifyListeners();
    } catch (e) {
      final msg = e is AdbError ? e.message : '$e';
      await stop();
      status = 'failed';
      error = msg;
      notifyListeners();
    }
  }

  final _display = Completer<int>();

  /// Opens [pkg] on the virtual screen, for the person using the phone right now. scrcpy's own
  /// way only knows the apps of the phone's first user.
  Future<void> _openApp(String pkg) async {
    try {
      final id = await _display.future.timeout(const Duration(seconds: 10));
      if (!RegExp(r'^[A-Za-z0-9_.]+$').hasMatch(pkg)) throw AdbError('Unknown app');
      const what = '-a android.intent.action.MAIN -c android.intent.category.LAUNCHER';
      final found = await Adb.out(['shell', 'cmd package resolve-activity --brief --user current $what $pkg'], serial: serial);
      final activity = launchActivity(found, pkg);
      if (activity == null) throw AdbError('It isn’t installed for the person using the phone now');
      final r = await Adb.out(['shell', "am start --user current --display $id $what -n '$activity' 2>&1"], serial: serial);
      if (r.contains('Error') || r.contains('Exception')) throw AdbError(r.trim().split('\n').last);
      unawaited(_watchApp(id));
    } catch (e) {
      if (status != 'live') return;
      debugPrint('open $pkg: $e');
      final msg = 'The app didn’t open on the phone. ${e is AdbError ? e.message : ''}'.trim();
      await stop();
      status = 'failed';
      error = msg;
      notifyListeners();
    }
  }

  /// The app was closed, on its screen or on the phone.
  VoidCallback? onAppClosed;

  /// Nothing else is on the app's screen, so without the app it would stay black.
  Future<void> _watchApp(int id) async {
    var seen = false, gone = 0;
    while (status == 'live') {
      await Future.delayed(const Duration(seconds: 2));
      if (status != 'live') return;
      final bool there;
      try {
        there = hasPage(await Adb.out(['shell', 'dumpsys activity activities | grep -E "^Display #|\\* Hist "'], serial: serial), id);
      } catch (_) {
        continue;
      }
      if (there) {
        seen = true;
        gone = 0;
      } else if (seen && ++gone == 2) {
        return onAppClosed?.call();
      }
    }
  }

  /// Whether an app has a page open on screen [id], from the lines of `dumpsys activity activities`.
  static bool hasPage(String out, int id) {
    var here = false;
    for (final l in const LineSplitter().convert(out)) {
      final d = RegExp(r'^Display #(\d+)').firstMatch(l);
      if (d != null) {
        here = d[1] == '$id';
      } else if (here && l.contains('* Hist ')) {
        return true;
      }
    }
    return false;
  }

  /// The activity in the output of `cmd package resolve-activity --brief`.
  static String? launchActivity(String out, String pkg) =>
      const LineSplitter().convert(out).map((l) => l.trim()).where((l) => RegExp(r'^[\w.]+/[\w.$]+$').hasMatch(l) && l.startsWith('$pkg/')).lastOrNull;

  /// The virtual screen's number in one of the server's log lines.
  static int? displayId(String line) => int.tryParse(RegExp(r'New display: .*\(id=(\d+)\)').firstMatch(line)?.group(1) ?? '');

  /// The virtual screen for a window of [w]x[h] at [ratio] pixels each: as many Android dp as the
  /// window has, so text and buttons get the size they have in other windows.
  static ({int w, int h, int dpi}) displayFor(double w, double h, double ratio) {
    final k = max(ratio, 1.5);
    return (w: max((w * k).round() & ~7, 8), h: max((h * k).round() & ~7, 8), dpi: (160 * k).round());
  }

  /// The local port the video player reads the picture from.
  Future<void> openPlayer() async {
    _relay = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _relay!.listen((c) {
      c.setOption(SocketOption.tcpNoDelay, true);
      void gone() {
        _players.remove(c);
        c.destroy();
      }

      unawaited(c.done.then((_) => gone(), onError: (_) => gone()));
      c.listen((_) {}, onDone: gone, onError: (_) => gone());
      // Every player starts with a full picture, also one that joins in the middle.
      c.add(kFiller);
      c.add(_tail.replay);
      _players.add(c);
    });
    videoUrl = 'tcp://127.0.0.1:${_relay!.port}';
  }

  void closePlayer() {
    _dropPlayers();
    unawaited(_relay?.close());
  }

  void _dropPlayers() {
    for (final c in _players.toList()) {
      c.destroy();
    }
    _players.clear();
  }

  StreamSubscription<Uint8List>? _videoSub;

  /// A piece of the H.264 stream from the device.
  void onVideo(Uint8List d) {
    bytesIn += d.length;
    _tail.add(d);
    for (final c in _players) {
      c.add(d);
    }
  }

  void _onVideoDone() {
    if (status == 'live') {
      status = 'ended';
      notifyListeners();
    }
    _dropPlayers();
  }

  void _onLog(String s) {
    for (final l in const LineSplitter().convert(s)) {
      if (l.trim().isEmpty) continue;
      _log.add(l);
      final id = displayId(l);
      if (id != null && !_display.isCompleted) _display.complete(id);
      if (_log.length > 60) _log.removeAt(0);
      debugPrint('scrcpy: $l');
    }
  }

  String get log => _log.join('\n');

  // ------------------------------------------------------------------ device messages

  final _dm = BytesBuilder();

  void _onDeviceMessage(Uint8List d) {
    _dm.add(d);
    var b = _dm.toBytes();
    var off = 0;
    while (b.length - off >= 1) {
      final type = b[off];
      if (type == 0) {
        // clipboard: u32 length + utf8 text
        if (b.length - off < 5) break;
        final len = ByteData.sublistView(b, off + 1, off + 5).getUint32(0);
        if (b.length - off < 5 + len) break;
        final text = utf8.decode(b.sublist(off + 5, off + 5 + len), allowMalformed: true);
        onPhoneClipboard?.call(text);
        off += 5 + len;
      } else if (type == 1) {
        // ack clipboard: u64 sequence
        if (b.length - off < 9) break;
        off += 9;
      } else if (type == 2) {
        // uhid output: u16 id, u16 size, data
        if (b.length - off < 5) break;
        final size = ByteData.sublistView(b, off + 3, off + 5).getUint16(0);
        if (b.length - off < 5 + size) break;
        off += 5 + size;
      } else {
        off = b.length; // unknown: drop
      }
    }
    _dm.clear();
    if (off < b.length) _dm.add(b.sublist(off));
  }

  // ------------------------------------------------------------------ input

  /// One control message to the device.
  void send(Uint8List m) {
    try {
      _control?.add(m);
    } catch (_) {}
  }

  /// A touch or mouse event at ([x], [y]) in video pixels. [action]: 0 down, 1 up, 2 move.
  void touch(int action, double x, double y, {int pointer = -1, int buttons = 1, double pressure = 1}) {
    if (videoW == 0 || videoH == 0) return;
    send(touchMessage(action, x, y, videoW, videoH, pointer: pointer, buttons: buttons, pressure: pressure));
  }

  void scroll(double x, double y, double dx, double dy) {
    if (videoW == 0 || videoH == 0) return;
    send(scrollMessage(x, y, videoW, videoH, dx, dy));
  }

  void key(int keycode, {int meta = 0}) {
    send(keyMessage(0, keycode, meta: meta));
    send(keyMessage(1, keycode, meta: meta));
  }

  void keyAction(int action, int keycode, {int meta = 0, int repeat = 0}) => send(keyMessage(action, keycode, meta: meta, repeat: repeat));

  void text(String t) {
    // The server takes at most 300 characters per message.
    for (var i = 0; i < t.length; i += 280) {
      send(textMessage(t.substring(i, min(t.length, i + 280))));
    }
  }

  /// Back, or turns the screen on when it's off.
  void back() {
    send(Uint8List.fromList([4, 0]));
    send(Uint8List.fromList([4, 1]));
  }

  // An app's own screen has neither; these would reach the phone's screen.
  void home() => target.virtual ? null : key(AKey.home);
  void recents() => target.virtual ? null : key(AKey.appSwitch);
  void rotate() => send(Uint8List.fromList([11]));
  void notificationsPanel() => send(Uint8List.fromList([5]));
  void settingsPanel() => send(Uint8List.fromList([6]));
  void collapsePanels() => send(Uint8List.fromList([7]));
  void setScreenPower(bool on) => send(Uint8List.fromList([10, on ? 1 : 0]));
  void startApp(String pkg) => send(startAppMessage(pkg));
  void resizeDisplay(int w, int h) => send(Uint8List.fromList([21, (w >> 8) & 0xff, w & 0xff, (h >> 8) & 0xff, h & 0xff]));

  /// Puts [text] on the phone's clipboard, and pastes it when [paste].
  void setClipboard(String text, {bool paste = false}) {
    final t = utf8.encode(text);
    final b = BytesBuilder()
      ..addByte(9)
      ..add(Uint8List(8)) // sequence 0: no ack wanted
      ..addByte(paste ? 1 : 0)
      ..add(_u32(t.length))
      ..add(t);
    send(b.toBytes());
  }

  /// Asks the phone to copy its selection, then send the clipboard.
  void getClipboard({int copyKey = 1}) => send(Uint8List.fromList([8, copyKey]));

  Future<void> stop() async {
    if (status == 'ended' && _server == null) return;
    status = 'ended';
    try {
      if (screenOff) setScreenPower(true);
    } catch (_) {}
    await _videoSub?.cancel();
    _video?.destroy();
    _control?.destroy();
    _dropPlayers();
    await _relay?.close();
    _server?.kill();
    _server = null;
    if (_fwdPort != null) await Adb.unforward(serial, _fwdPort!);
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(stop());
    super.dispose();
  }
}

Uint8List _u32(int v) => Uint8List(4)..buffer.asByteData().setUint32(0, v);

/// scrcpy control message: inject touch (type 2), 32 bytes.
Uint8List touchMessage(int action, double x, double y, int w, int h, {int pointer = -1, int buttons = 1, double pressure = 1}) {
  final b = ByteData(32);
  b.setUint8(0, 2);
  b.setUint8(1, action);
  b.setInt64(2, pointer);
  b.setInt32(10, x.round().clamp(0, w));
  b.setInt32(14, y.round().clamp(0, h));
  b.setUint16(18, w);
  b.setUint16(20, h);
  b.setUint16(22, action == 1 ? 0 : (pressure.clamp(0, 1) * 0xffff).round());
  b.setInt32(24, pointer == -1 ? (action == 2 ? 0 : buttons) : 0); // action button
  b.setInt32(28, pointer == -1 && action != 1 ? buttons : 0); // buttons held
  return b.buffer.asUint8List();
}

/// scrcpy control message: inject scroll (type 3), 21 bytes. [dx], [dy] in notches (−16..16).
Uint8List scrollMessage(double x, double y, int w, int h, double dx, double dy) {
  int fixed(double v) => ((v / 16).clamp(-1.0, 1.0) * 0x7fff).round();
  final b = ByteData(21);
  b.setUint8(0, 3);
  b.setInt32(1, x.round().clamp(0, w));
  b.setInt32(5, y.round().clamp(0, h));
  b.setUint16(9, w);
  b.setUint16(11, h);
  b.setInt16(13, fixed(dx));
  b.setInt16(15, fixed(dy));
  b.setInt32(17, 0);
  return b.buffer.asUint8List();
}

/// scrcpy control message: inject keycode (type 0), 14 bytes.
Uint8List keyMessage(int action, int keycode, {int meta = 0, int repeat = 0}) {
  final b = ByteData(14);
  b.setUint8(0, 0);
  b.setUint8(1, action);
  b.setInt32(2, keycode);
  b.setInt32(6, repeat);
  b.setInt32(10, meta);
  return b.buffer.asUint8List();
}

/// scrcpy control message: inject text (type 1).
Uint8List textMessage(String text) {
  final t = utf8.encode(text);
  return (BytesBuilder()
        ..addByte(1)
        ..add(_u32(t.length))
        ..add(t))
      .toBytes();
}

/// scrcpy control message: start app (type 16), name length in one byte.
Uint8List startAppMessage(String pkg) {
  final t = utf8.encode(pkg);
  return (BytesBuilder()
        ..addByte(16)
        ..addByte(t.length.clamp(0, 255))
        ..add(t.take(255).toList()))
      .toBytes();
}
