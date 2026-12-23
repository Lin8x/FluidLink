import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// The Android side of FluidLink (MainActivity.kt and friends): photos from MediaStore,
/// notifications, texts, the clipboard, ringing, media keys and the connection service.
/// Every call is safe on other systems: it returns null or an empty answer.
class Native {
  static const _ch = MethodChannel('fluidlink/native');
  static const _ev = EventChannel('fluidlink/events');
  static Stream<Map>? _events;

  static bool get on => Platform.isAndroid;

  static Future<T?> call<T>(String method, [Map<String, Object?>? args]) async {
    if (!on) return null;
    try {
      return await _ch.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw NativeError(e.message ?? e.code);
    } on MissingPluginException {
      return null;
    }
  }

  static Future<Map> map(String method, [Map<String, Object?>? args]) async => Map.from(await call<Map>(method, args) ?? const {});
  static Future<List<Map>> list(String method, [Map<String, Object?>? args]) async => [for (final m in await call<List>(method, args) ?? const []) Map.from(m as Map)];

  /// Notifications posted or removed, texts received, new photos, battery changes.
  static Stream<Map> get events => _events ??= on ? _ev.receiveBroadcastStream().map((e) => Map.from(e as Map)).asBroadcastStream() : const Stream.empty();
}

class NativeError implements Exception {
  final String message;
  NativeError(this.message);
  @override
  String toString() => message;
}
