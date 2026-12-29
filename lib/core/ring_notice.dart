import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter/services.dart';

/// The computer's own notification while a linked device rings it, with a way to stop. (On
/// Android that is Ringer.kt.) Linux: the desktop's notification service. macOS and Windows: the
/// runner, over a small channel (MainFlutterWindow.swift, flutter_window.cpp).
class RingNotice {
  static const _ch = MethodChannel('fluidlink/ring');

  /// The desktop's message bus (tests have their own).
  final DBusClient Function() _connect;
  RingNotice({DBusClient Function()? bus}) : _connect = bus ?? DBusClient.session;

  void Function()? _onStop;
  DBusClient? _bus;
  int _id = 0;

  /// Shows it, or replaces the one that is there. False when the computer doesn't show it.
  Future<bool> show(String name, void Function() onStop) async {
    _onStop = onStop;
    final title = '$name is ringing this computer';
    try {
      if (Platform.isLinux) return await _linux(title).timeout(const Duration(seconds: 3));
      if (!Platform.isMacOS && !Platform.isWindows) return false;
      _ch.setMethodCallHandler((c) async {
        if (c.method == 'stop') _stopped();
      });
      return await _ch.invokeMethod<bool>('show', {'title': title}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Another notification that stays until it is answered, with one button (Linux only).
  Future<bool> showText(String title, {required String action, required void Function() onStop}) async {
    _onStop = onStop;
    try {
      return Platform.isLinux && await _linux(title, action: action, category: 'device').timeout(const Duration(seconds: 3));
    } catch (_) {
      return false;
    }
  }

  Future<void> hide() async {
    _onStop = null;
    try {
      if (Platform.isLinux) {
        final bus = _bus, id = _id;
        _bus = null;
        _id = 0;
        if (bus == null) return;
        try {
          if (id != 0) await _service(bus).callMethod(_name, 'CloseNotification', [DBusUint32(id)]).timeout(const Duration(seconds: 3));
        } finally {
          await bus.close();
        }
      } else if (Platform.isMacOS || Platform.isWindows) {
        await _ch.invokeMethod<void>('hide');
      }
    } catch (_) {}
  }

  /// macOS asks once whether FluidLink may show notifications.
  static Future<void> ask() async {
    if (!Platform.isMacOS) return;
    try {
      await _ch.invokeMethod<void>('ask');
    } catch (_) {}
  }

  void _stopped() {
    final f = _onStop;
    _onStop = null;
    f?.call();
  }

  static const _name = 'org.freedesktop.Notifications';
  static final _path = DBusObjectPath('/org/freedesktop/Notifications');
  DBusRemoteObject _service(DBusClient c) => DBusRemoteObject(c, name: _name, path: _path);

  Future<bool> _linux(String title, {String action = 'Stop ringing', String category = 'call.incoming'}) async {
    var bus = _bus;
    if (bus == null) {
      bus = _bus = _connect();
      void on(String signal, bool Function(List<DBusValue> v) stops) {
        DBusSignalStream(bus!, interface: _name, name: signal, path: _path).listen((s) {
          if (s.values.length > 1 && s.values.first == DBusUint32(_id) && stops(s.values)) _stopped();
        }, onError: (_) {});
      }

      on('ActionInvoked', (_) => true);
      on('NotificationClosed', (v) => v[1] == const DBusUint32(2)); // the person closed it
    }
    final r = await _service(bus).callMethod(_name, 'Notify', [
      const DBusString('FluidLink'),
      DBusUint32(_id),
      const DBusString('io.github.lin8x.fluidlink'),
      DBusString(title),
      const DBusString('Click to stop'),
      DBusArray.string(['default', action, 'stop', action]),
      DBusDict.stringVariant({
        'urgency': const DBusByte(2), // stays until it is stopped, also in "do not disturb"
        'category': DBusString(category),
        'desktop-entry': const DBusString('io.github.lin8x.fluidlink'),
        'suppress-sound': const DBusBoolean(true),
      }),
      const DBusInt32(0),
    ], replySignature: DBusSignature('u'));
    _id = r.returnValues.first.asUint32();
    return true;
  }
}
