import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'pc_input.dart';

/// What takes this computer's screen and plays the mouse and keyboard. Tests have their own.
abstract class Capture {
  bool get available;

  /// The desktop asks the person itself (Linux with Wayland).
  bool get asks;
  Future<bool> locked();

  /// Starts, and answers through [onPacket] until [stop]. [onEnd]: it ended by itself, with the
  /// reason in words, or an empty one when it was stopped in the desktop.
  void start({required int size, required int kbps, required int fps, required String token, required void Function(PcPacket p) onPacket, required void Function(String why) onEnd});
  void stop();
  void ack(int seq);

  /// A new player: begin with a full picture.
  void restart();
  void rate(int kbps);
  void screen(int index);
  void input(PcInput i);
}

typedef _Cb = Void Function(Int32 kind, Pointer<Uint8> data, Int32 len, Int32 a, Int32 b);

/// native/screen, next to the app.
class ScreenLib implements Capture {
  DynamicLibrary? _lib;
  bool _tried = false;
  NativeCallable<_Cb>? _cb;

  DynamicLibrary? get _open {
    if (_tried) return _lib;
    _tried = true;
    if (!Platform.isLinux && !Platform.isWindows) return null;
    try {
      final dir = p.dirname(Platform.resolvedExecutable);
      final path = Platform.isLinux ? p.join(dir, 'lib', 'libfluidlink_screen.so') : p.join(dir, 'fluidlink_screen.dll');
      if (!File(path).existsSync()) return null;
      final l = DynamicLibrary.open(path);
      if (l.lookupFunction<Int32 Function(), int Function()>('fls_version')() == 1) _lib = l;
    } catch (e) {
      debugPrint('screen library: $e');
    }
    return _lib;
  }

  @override
  bool get available => _open != null;

  static bool get wayland => Platform.isLinux && (Platform.environment['XDG_SESSION_TYPE'] == 'wayland' || (Platform.environment['WAYLAND_DISPLAY'] ?? '').isNotEmpty);
  @override
  bool get asks => wayland;

  late final _ack = _i1('fls_ack'), _rate = _i1('fls_rate'), _screen = _i1('fls_screen');
  late final _restart = _v0('fls_restart'), _stop = _v0('fls_stop');
  late final _move = _i2('fls_move'), _button = _i2('fls_button'), _wheel = _i2('fls_wheel');
  late final _key = _lib!.lookupFunction<Void Function(Uint32, Int32), void Function(int, int)>('fls_key');
  late final _text = _lib!.lookupFunction<Void Function(Uint32), void Function(int)>('fls_text');
  late final _free = _lib!.lookupFunction<Void Function(Pointer<Uint8>), void Function(Pointer<Uint8>)>('fls_free');
  late final _alloc = _lib!.lookupFunction<Pointer<Uint8> Function(Int32), Pointer<Uint8> Function(int)>('fls_alloc');
  late final _start = _lib!
      .lookupFunction<Void Function(Int32, Int32, Int32, Int32, Pointer<Uint8>, Pointer<NativeFunction<_Cb>>), void Function(int, int, int, int, Pointer<Uint8>, Pointer<NativeFunction<_Cb>>)>(
        'fls_start',
      );

  void Function() _v0(String n) => _lib!.lookupFunction<Void Function(), void Function()>(n);
  void Function(int) _i1(String n) => _lib!.lookupFunction<Void Function(Int32), void Function(int)>(n);
  void Function(int, int) _i2(String n) => _lib!.lookupFunction<Void Function(Int32, Int32), void Function(int, int)>(n);

  @override
  Future<bool> locked() async {
    if (Platform.isWindows) return _lib!.lookupFunction<Int32 Function(), int Function()>('fls_locked')() != 0;
    return linuxLocked();
  }

  @override
  void start({required int size, required int kbps, required int fps, required String token, required void Function(PcPacket p) onPacket, required void Function(String why) onEnd}) {
    stop();
    late final NativeCallable<_Cb> cb;
    void got(int kind, Pointer<Uint8> data, int len, int a, int b) {
      final d = Uint8List.fromList(data.asTypedList(len));
      _free(data);
      if (!identical(cb, _cb)) return; // from one that was stopped
      if (kind == 2) {
        onEnd(utf8.decode(d, allowMalformed: true));
      } else {
        onPacket(PcPacket(kind, d, seq: b, full: a != 0));
      }
    }

    cb = _cb = NativeCallable<_Cb>.listener(got);
    final t = utf8.encode(token);
    final c = _alloc(t.length + 1);
    c.asTypedList(t.length + 1)
      ..setAll(0, t)
      ..[t.length] = 0;
    _start(asks ? 1 : 0, size, kbps, fps, c, cb.nativeFunction);
    _free(c);
  }

  @override
  void stop() {
    final cb = _cb;
    if (cb == null) return;
    _cb = null;
    _stop();
    // What it still had to say is on its way to this isolate.
    Future.delayed(const Duration(seconds: 2), cb.close);
  }

  @override
  void ack(int seq) => _ack(seq);
  @override
  void restart() => _restart();
  @override
  void rate(int kbps) => _rate(kbps);
  @override
  void screen(int index) => _screen(index);

  @override
  void input(PcInput i) {
    switch (i) {
      case PcMove(:final x, :final y):
        _move(x, y);
      case PcButton(:final button, :final down):
        _button(button, down ? 1 : 0);
      case PcWheel(:final dx, :final dy):
        _wheel(dx, dy);
      case PcKey(:final sym, :final down):
        _key(sym, down ? 1 : 0);
      case PcText(:final text):
        text.runes.forEach(_text);
      default:
    }
  }
}

/// Whether this Linux session is locked: what the session manager knows, or the desktop's own
/// screen locker.
Future<bool> linuxLocked({DBusClient Function()? system, DBusClient Function()? session}) async {
  Future<bool> ask(DBusClient Function() open, Future<bool> Function(DBusClient c) f) async {
    final c = open();
    try {
      return await f(c).timeout(const Duration(seconds: 2));
    } catch (_) {
      return false;
    } finally {
      await c.close().catchError((_) {});
    }
  }

  final r = await Future.wait([
    ask(
      system ?? DBusClient.system,
      (c) async => (await DBusRemoteObject(
        c,
        name: 'org.freedesktop.login1',
        path: DBusObjectPath('/org/freedesktop/login1/session/auto'),
      ).getProperty('org.freedesktop.login1.Session', 'LockedHint')).asBoolean(),
    ),
    for (final n in ['org.freedesktop.ScreenSaver', 'org.gnome.ScreenSaver'])
      ask(session ?? DBusClient.session, (c) async {
        final o = DBusRemoteObject(c, name: n, path: DBusObjectPath('/${n.replaceAll('.', '/')}'));
        return (await o.callMethod(n, 'GetActive', [], replySignature: DBusSignature('b'), noAutoStart: true)).returnValues.first.asBoolean();
      }),
  ]);
  return r.any((l) => l);
}
