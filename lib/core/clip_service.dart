import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'clip.dart';
import 'engine.dart';
import 'native.dart';
import 'store.dart';
import 'util.dart';

/// This device's side of clipboard sharing: notices new copies here, puts copies from other
/// devices on the clipboard (and takes them off again after the expiry time if nothing else was
/// copied), and handles the phone's "Send clipboard" actions.
///
/// Computers watch the clipboard once a second while any linked device gets automatic copies,
/// and not at all otherwise. Android only lets the app in front read the clipboard, so the phone
/// reads it when FluidLink opens, and through its notification action, tile and share sheet.
class ClipService {
  final Engine engine;
  final void Function(String message) toast;
  ClipService(this.engine, this.toast);

  Timer? _poll;
  bool _front = true;
  String _lastText = '';
  String? _lastPicture;
  DateTime _lastPictureCheck = DateTime(0);
  Timer? _expire;

  void start() {
    engine.onClip = _apply;
    engine.host.onRemoteClip = (from, item, {required auto}) => engine.remoteClip(from, item, auto: auto);
    engine.host.onSendClip = _phoneSend;
    engine.addListener(_reschedule);
    _reschedule();
  }

  void dispose() {
    _poll?.cancel();
    _expire?.cancel();
    engine.removeListener(_reschedule);
  }

  void setFront(bool front) {
    _front = front;
    if (front) unawaited(check()); // Android: the one moment the phone may read it
    _reschedule();
  }

  void _reschedule() {
    final want = engine.clipWatched && (isDesktop || _front);
    if (want && _poll == null) {
      _poll = Timer.periodic(const Duration(seconds: 1), (_) => check());
    } else if (!want && _poll != null) {
      _poll!.cancel();
      _poll = null;
    }
  }

  /// Looks at this device's clipboard and hands a new copy to the engine.
  Future<void> check() async {
    if (!engine.settings.shareClipboard) return;
    try {
      var text = isDesktop ? await DesktopClip.readText() : null;
      text ??= (await Clipboard.getData(Clipboard.kTextPlain))?.text;
      if (text != null && text.isNotEmpty) {
        if (text == _lastText || text == _private) return;
        _lastText = text;
        engine.localClip(ClipItem(text: text), secret: await _secret());
        return;
      }
      // No text: maybe a picture (looked at every few seconds, it means running a helper).
      if (!isDesktop || DateTime.now().difference(_lastPictureCheck) < const Duration(seconds: 3)) return;
      _lastPictureCheck = DateTime.now();
      final png = await DesktopClip.readPicture();
      if (png == null) return;
      final item = ClipItem(png: png);
      if (item.hash == _lastPicture) return;
      _lastPicture = item.hash;
      engine.localClip(item, secret: await _secret());
    } catch (_) {}
  }

  String? _private;

  /// Copies something that must stay on this device (a linking code): clipboard sharing never
  /// sends it, and it's cleared after a minute.
  Future<void> copyPrivate(String text) async {
    _private = _lastText = text;
    await Clipboard.setData(ClipboardData(text: text));
    Timer(const Duration(minutes: 1), () async {
      if ((await Clipboard.getData(Clipboard.kTextPlain))?.text == text) {
        _lastText = '';
        await Clipboard.setData(const ClipboardData(text: ''));
      }
    });
  }

  Future<bool> _secret() async {
    if (Platform.isAndroid) return await Native.call<bool>('clipSensitive').catchError((_) => false) ?? false;
    if (isDesktop) return DesktopClip.secret();
    return false;
  }

  /// A copy from another device: on the clipboard, a note, and gone again after the expiry
  /// time if it's still the thing on the clipboard.
  Future<void> _apply(Peer from, ClipItem item) async {
    if (item.text != null) {
      _lastText = item.text!;
      await Clipboard.setData(ClipboardData(text: item.text!));
    } else if (item.png != null) {
      _lastPicture = item.hash;
      final ok = Platform.isAndroid ? await _phonePicture(item.png!) : await DesktopClip.writePicture(item.png!);
      if (!ok) {
        toast('${from.name} sent a picture, but this device can’t put pictures on its clipboard');
        return;
      }
    }
    toast('Copied from ${from.name}');
    _expire?.cancel();
    final secs = engine.settings.clipExpire;
    if (secs > 0) {
      _expire = Timer(Duration(seconds: secs), () async {
        if (item.text != null) {
          final now = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
          if (now == item.text) {
            _lastText = '';
            await Clipboard.setData(const ClipboardData(text: ''));
          }
        }
      });
    }
  }

  Future<bool> _phonePicture(Uint8List png) async {
    final f = File('${Directory.systemTemp.path}/fluidlink-clip.png');
    await f.writeAsBytes(png);
    return await Native.call<bool>('setClipPicture', {'path': f.path}).catchError((_) => false) ?? false;
  }

  /// The phone's "Send clipboard" (notification, Quick Settings tile, share sheet).
  Future<void> _phoneSend(Map e) async {
    if (e['sensitive'] == true) {
      toast('Not sent: that copy is marked private');
      return;
    }
    ClipItem? item;
    if (e['text'] is String && (e['text'] as String).isNotEmpty) item = ClipItem(text: e['text'] as String);
    if (e['path'] is String) {
      final f = File(e['path'] as String);
      if (f.existsSync()) item = ClipItem(png: await f.readAsBytes());
    }
    if (item?.text != null && item!.text == _private) {
      toast('Not sent: that copy stays on this device');
      return;
    }
    if (item == null) {
      toast('The clipboard is empty');
      return;
    }
    final n = await engine.sendClipEverywhere(item);
    toast(n == 0 ? 'No linked device is online' : 'Clipboard sent');
  }

  /// "Send clipboard to …" from the app (Tools, the device card, the palette, Ctrl+Shift+C).
  Future<ClipItem?> current() async {
    var text = isDesktop ? await DesktopClip.readText() : null;
    text ??= (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (text != null && text == _private) return null;
    if (text != null && text.isNotEmpty) return ClipItem(text: text);
    if (isDesktop) {
      final png = await DesktopClip.readPicture();
      if (png != null) return ClipItem(png: png);
    }
    return null;
  }
}
