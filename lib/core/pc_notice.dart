import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'ring_notice.dart';
import 'screen_lib.dart';

/// What this computer shows for as long as a phone sees it: a small bar above everything else with
/// Stop (drawn by the runner: my_application.cc, pill.cpp). On Wayland apps can't place a window
/// there, so it is a notification that stays.
class PcNotice {
  static const _ch = MethodChannel('fluidlink/pill');
  final _note = RingNotice();
  String _shown = '';

  Future<void> show(String name, {required bool control, required void Function() onStop}) async {
    final text = control ? '$name is using this PC' : '$name sees this PC';
    if (text == _shown) return;
    _shown = text;
    try {
      if (ScreenLib.wayland) {
        await _note.showText(text, action: 'Stop', onStop: onStop);
        return;
      }
      if (!Platform.isLinux && !Platform.isWindows) return;
      _ch.setMethodCallHandler((c) async {
        if (c.method == 'stop') onStop();
      });
      await _ch.invokeMethod<void>('show', {'text': text});
    } catch (_) {}
  }

  Future<void> hide() async {
    if (_shown.isEmpty) return;
    _shown = '';
    try {
      if (ScreenLib.wayland) {
        await _note.hide();
      } else {
        await _ch.invokeMethod<void>('hide');
      }
    } catch (_) {}
  }
}
