@TestOn('linux')
library;

import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluidlink/core/ring_notice.dart';

/// Stands in for the desktop's notification service, on a message bus of its own.
class _Desktop extends DBusObject {
  final shown = <int, List<DBusValue>>{};
  final closed = <int>[];
  int _last = 0;
  _Desktop() : super(DBusObjectPath('/org/freedesktop/Notifications'));

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    switch (call.name) {
      case 'Notify':
        final old = call.values[1].asUint32();
        final id = old != 0 ? old : ++_last;
        shown[id] = call.values;
        return DBusMethodSuccessResponse([DBusUint32(id)]);
      case 'CloseNotification':
        final id = call.values[0].asUint32();
        shown.remove(id);
        closed.add(id);
        await gone(id, 3);
        return DBusMethodSuccessResponse();
    }
    return DBusMethodErrorResponse.unknownMethod();
  }

  Future<void> press(int id, String action) => emitSignal('org.freedesktop.Notifications', 'ActionInvoked', [DBusUint32(id), DBusString(action)]);
  Future<void> gone(int id, int reason) => emitSignal('org.freedesktop.Notifications', 'NotificationClosed', [DBusUint32(id), DBusUint32(reason)]);
}

void main() {
  late Directory tmp;
  late DBusServer server;
  late DBusClient service;
  late DBusAddress address;
  late _Desktop desktop;
  late RingNotice notice;
  var stops = 0;
  Future<void> wait() => Future.delayed(const Duration(milliseconds: 150));

  setUp(() async {
    stops = 0;
    tmp = await Directory.systemTemp.createTemp('fl-bus');
    server = DBusServer();
    address = await server.listenAddress(DBusAddress.unix(dir: tmp));
    service = DBusClient(address);
    desktop = _Desktop();
    await service.registerObject(desktop);
    await service.requestName('org.freedesktop.Notifications');
    notice = RingNotice(bus: () => DBusClient(address));
  });

  tearDown(() async {
    await notice.hide();
    await service.close();
    await server.close();
    await tmp.delete(recursive: true);
  });

  test('says who rings, offers Stop, and goes away', () async {
    expect(await notice.show('Maya’s phone', () => stops++), isTrue);
    final n = desktop.shown.values.single;
    expect(n[3].asString(), 'Maya’s phone is ringing this computer');
    expect(n[5].asStringArray(), containsAllInOrder(['stop', 'Stop ringing']));
    await desktop.press(desktop.shown.keys.single + 7, 'stop'); // some other app's
    await wait();
    expect(stops, 0);
    // Rung again: the same notification, not a second one.
    await notice.show('Maya’s tablet', () => stops++);
    expect(desktop.shown, hasLength(1));
    await notice.hide();
    expect(desktop.closed, [1]);
    expect(stops, 0, reason: 'taking it away is not the person stopping it');
  });

  test('its button and closing it both stop the ringing, once', () async {
    await notice.show('Maya’s phone', () => stops++);
    await desktop.press(1, 'stop');
    await desktop.gone(1, 2);
    await wait();
    expect(stops, 1);
    await notice.hide();
    await notice.show('Maya’s phone', () => stops++);
    await desktop.gone(desktop.shown.keys.last, 2);
    await wait();
    expect(stops, 2);
  });

  test('without a notification service it says so', () async {
    await service.releaseName('org.freedesktop.Notifications');
    expect(await notice.show('Maya’s phone', () => stops++), isFalse);
  });
}
