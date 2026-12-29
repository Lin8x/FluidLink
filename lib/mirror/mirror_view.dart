import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'phone_share.dart';
import 'scrcpy.dart';

/// Shows a [MirrorSession]'s video and sends clicks, touches, scrolling and typing back to
/// the device. Left click or touch taps, right click is Back, middle click is Home, the wheel
/// scrolls, and the keyboard types on the device while the view has focus.
class MirrorView extends StatefulWidget {
  /// Tests of the page around it have no video player.
  @visibleForTesting
  static bool noPlayer = false;
  final MirrorSession session;
  final bool autofocus;
  final void Function(int w, int h)? onSize;

  /// Esc and F11 leave full screen instead of going to the device.
  final VoidCallback? onExit;

  /// F11 enters full screen.
  final VoidCallback? onFullScreen;

  /// Clicked while the device only shows its screen.
  final VoidCallback? onNoControl;
  const MirrorView({super.key, this.onNoControl, required this.session, this.autofocus = true, this.onSize, this.onExit, this.onFullScreen});
  @override
  State<MirrorView> createState() => MirrorViewState();
}

class MirrorViewState extends State<MirrorView> {
  late final Player _player = Player(
    configuration: const PlayerConfiguration(bufferSize: 1 << 20, logLevel: MPVLogLevel.warn, title: 'FluidLink'),
  );
  late final VideoController _video = VideoController(_player);
  final _focus = FocusNode(debugLabel: 'mirror');
  StreamSubscription<int?>? _w, _h;
  StreamSubscription<String>? _errors;
  String? _opened;
  int _vw = 0, _vh = 0;
  final Set<int> _fingers = {};
  int? _mouseButtons;

  MirrorSession get s => widget.session;

  @override
  void initState() {
    super.initState();
    if (MirrorView.noPlayer) return;
    _errors = _player.stream.error.listen((e) => debugPrint('player: $e'));
    s.addListener(_onSession);
    _w = _player.stream.width.listen((v) => _setSize(v ?? 0, _vh));
    _h = _player.stream.height.listen((v) => _setSize(_vw, v ?? 0));
    _onSession();
  }

  void _setSize(int w, int h) {
    if (w == _vw && h == _vh) return;
    setState(() {
      _vw = w;
      _vh = h;
    });
    s.videoW = w;
    s.videoH = h;
    if (w > 0 && h > 0) widget.onSize?.call(w, h);
  }

  Future<void> _onSession() async {
    final url = s.videoUrl;
    if (s.status == 'live' && url != null && _opened != url) {
      _opened = url;
      final np = _player.platform;
      if (np is NativePlayer) {
        // Lowest delay: no buffering, show each frame as soon as it's decoded.
        for (final (k, v) in [
          // media_kit opens every address through a playlist file, where the player refuses tcp://.
          // The only address here is FluidLink's own, on this computer.
          ('load-unsafe-playlists', 'yes'),
          // For finding out why a picture doesn't show.
          if (Platform.environment['FLUIDLINK_PLAYER_LOG'] case final String log) ...[('msg-level', 'all=v'), ('log-file', log)],
          // media_kit's 5 seconds would end the video whenever the screen stands still that long.
          ('network-timeout', '0'),
          ('profile', 'low-latency'),
          ('demuxer-lavf-format', 'h264'),
          ('demuxer-lavf-o', 'fflags=+nobuffer'),
          // Enough of the stream to read its size from the first frames.
          ('demuxer-lavf-probesize', '65536'),
          ('demuxer-lavf-analyzeduration', '0.1'),
          ('untimed', 'yes'),
          ('cache', 'no'),
          ('interpolation', 'no'),
          ('audio', 'no'),
          ('keep-open', 'yes'),
        ]) {
          try {
            await np.setProperty(k, v);
          } catch (e) {
            debugPrint('player option $k: $e');
          }
        }
      }
      await _player.open(Media(url), play: true);
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    s.removeListener(_onSession);
    _w?.cancel();
    _h?.cancel();
    _errors?.cancel();
    if (!MirrorView.noPlayer) _player.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Where the video is drawn inside a box of [size] (letterboxed, aspect kept).
  Rect _videoRect(Size size) {
    if (_vw == 0 || _vh == 0) return Offset.zero & size;
    final scale = (size.width / _vw) < (size.height / _vh) ? size.width / _vw : size.height / _vh;
    final w = _vw * scale, h = _vh * scale;
    return Rect.fromLTWH((size.width - w) / 2, (size.height - h) / 2, w, h);
  }

  (double, double)? _map(Offset local, Size size) {
    final r = _videoRect(size);
    if (!r.contains(local)) return null;
    return ((local.dx - r.left) / r.width * _vw, (local.dy - r.top) / r.height * _vh);
  }

  void _down(PointerDownEvent e, Size size) {
    _focus.requestFocus();
    if (!s.canControl) {
      widget.onNoControl?.call();
      return;
    }
    final pt = _map(e.localPosition, size);
    if (pt == null) return;
    if (e.kind == PointerDeviceKind.mouse) {
      if (e.buttons & kSecondaryMouseButton != 0) {
        s.back();
        return;
      }
      if (e.buttons & kMiddleMouseButton != 0) {
        s.home();
        return;
      }
      _mouseButtons = 1;
      s.touch(0, pt.$1, pt.$2);
    } else {
      _fingers.add(e.pointer);
      s.touch(0, pt.$1, pt.$2, pointer: e.pointer, pressure: e.pressure == 0 ? 1 : e.pressure);
    }
  }

  void _move(PointerMoveEvent e, Size size) {
    final r = _videoRect(size);
    final local = Offset(e.localPosition.dx.clamp(r.left, r.right), e.localPosition.dy.clamp(r.top, r.bottom));
    final pt = _map(local, size);
    if (pt == null) return;
    if (e.kind == PointerDeviceKind.mouse) {
      if (_mouseButtons != null) s.touch(2, pt.$1, pt.$2);
    } else if (_fingers.contains(e.pointer)) {
      s.touch(2, pt.$1, pt.$2, pointer: e.pointer, pressure: e.pressure == 0 ? 1 : e.pressure);
    }
  }

  void _up(PointerEvent e, Size size) {
    final r = _videoRect(size);
    final local = Offset(e.localPosition.dx.clamp(r.left, r.right), e.localPosition.dy.clamp(r.top, r.bottom));
    final pt = _map(local, size) ?? (0.0, 0.0);
    if (e.kind == PointerDeviceKind.mouse) {
      if (_mouseButtons != null) s.touch(1, pt.$1, pt.$2);
      _mouseButtons = null;
    } else if (_fingers.remove(e.pointer)) {
      s.touch(1, pt.$1, pt.$2, pointer: e.pointer);
    }
  }

  void _scroll(PointerSignalEvent e, Size size) {
    if (e is! PointerScrollEvent) return;
    final pt = _map(e.localPosition, size);
    if (pt == null) return;
    s.scroll(pt.$1, pt.$2, -e.scrollDelta.dx / 40, -e.scrollDelta.dy / 40);
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    final hw = HardwareKeyboard.instance;
    final ctrl = hw.isControlPressed || hw.isMetaPressed;
    if (e is KeyDownEvent && widget.onExit != null && (e.logicalKey == LogicalKeyboardKey.escape || e.logicalKey == LogicalKeyboardKey.f11)) {
      widget.onExit!();
      return KeyEventResult.handled;
    }
    if (e is KeyDownEvent && widget.onFullScreen != null && e.logicalKey == LogicalKeyboardKey.f11) {
      widget.onFullScreen!();
      return KeyEventResult.handled;
    }
    // Paste this computer's clipboard on the device.
    if (e is KeyDownEvent && ctrl && e.logicalKey == LogicalKeyboardKey.keyV) {
      Clipboard.getData(Clipboard.kTextPlain).then((d) {
        if (d?.text != null) s.setClipboard(d!.text!, paste: true);
      });
      return KeyEventResult.handled;
    }
    // Copy on the device: it sends its clipboard back, which lands on this computer.
    if (e is KeyDownEvent && ctrl && (e.logicalKey == LogicalKeyboardKey.keyC || e.logicalKey == LogicalKeyboardKey.keyX)) {
      s.getClipboard(copyKey: e.logicalKey == LogicalKeyboardKey.keyX ? 2 : 1);
      return KeyEventResult.handled;
    }
    final code = androidKey(e.logicalKey);
    final meta = (hw.isShiftPressed ? AKey.metaShift : 0) | (hw.isAltPressed ? AKey.metaAlt : 0) | (hw.isControlPressed ? AKey.metaCtrl : 0);
    if (code != null && (ctrl || hw.isAltPressed || !_isPrintable(e))) {
      if (e is KeyDownEvent) s.keyAction(0, code, meta: meta);
      if (e is KeyRepeatEvent) s.keyAction(0, code, meta: meta, repeat: 1);
      if (e is KeyUpEvent) s.keyAction(1, code, meta: meta);
      return KeyEventResult.handled;
    }
    if ((e is KeyDownEvent || e is KeyRepeatEvent) && _isPrintable(e)) {
      s.text(e.character!);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  bool _isPrintable(KeyEvent e) {
    final c = e.character;
    return c != null && c.isNotEmpty && c.codeUnitAt(0) >= 32 && c.codeUnitAt(0) != 127;
  }

  @override
  Widget build(BuildContext context) {
    final live = s.status == 'live';
    return Focus(
      focusNode: _focus,
      autofocus: widget.autofocus,
      onKeyEvent: _key,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          return Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(
                color: Colors.black,
                child: MirrorView.noPlayer ? const SizedBox.expand() : Video(controller: _video, controls: NoVideoControls, fill: Colors.black, fit: BoxFit.contain),
              ),
              Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (e) => _down(e, size),
                onPointerMove: (e) => _move(e, size),
                onPointerUp: (e) => _up(e, size),
                onPointerCancel: (e) => _up(e, size),
                onPointerSignal: (e) => _scroll(e, size),
                child: const SizedBox.expand(),
              ),
              if (!live || _vw == 0)
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (s.status == 'starting' || (live && _vw == 0)) const CircularProgressIndicator(),
                      const SizedBox(height: 12),
                      Text(
                        switch (s.status) {
                          'starting' when s.waiting => 'Tap Show on the phone, then Share screen',
                          'starting' => 'Connecting to the screen…',
                          'failed' => s.error ?? 'Couldn’t start sharing the screen',
                          'ended' => (s is PhoneShare ? (s as PhoneShare).endedWhy : null) ?? 'Screen sharing stopped',
                          _ => 'Waiting for the first picture…',
                        },
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Android key codes for the keys a computer keyboard sends that aren't plain text.
int? androidKey(LogicalKeyboardKey k) {
  final m = <LogicalKeyboardKey, int>{
    LogicalKeyboardKey.enter: AKey.enter,
    LogicalKeyboardKey.numpadEnter: AKey.enter,
    LogicalKeyboardKey.backspace: AKey.del,
    LogicalKeyboardKey.delete: AKey.forwardDel,
    LogicalKeyboardKey.tab: AKey.tab,
    LogicalKeyboardKey.escape: AKey.back,
    LogicalKeyboardKey.arrowUp: AKey.dpadUp,
    LogicalKeyboardKey.arrowDown: AKey.dpadDown,
    LogicalKeyboardKey.arrowLeft: AKey.dpadLeft,
    LogicalKeyboardKey.arrowRight: AKey.dpadRight,
    LogicalKeyboardKey.home: AKey.moveHome,
    LogicalKeyboardKey.end: AKey.moveEnd,
    LogicalKeyboardKey.pageUp: AKey.pageUp,
    LogicalKeyboardKey.pageDown: AKey.pageDown,
    LogicalKeyboardKey.space: AKey.space,
    LogicalKeyboardKey.mediaPlayPause: AKey.mediaPlayPause,
    LogicalKeyboardKey.mediaTrackNext: AKey.mediaNext,
    LogicalKeyboardKey.mediaTrackPrevious: AKey.mediaPrev,
    LogicalKeyboardKey.audioVolumeUp: AKey.volUp,
    LogicalKeyboardKey.audioVolumeDown: AKey.volDown,
  };
  final hit = m[k];
  if (hit != null) return hit;
  final id = k.keyId;
  // Letters a-z: Android 29..54. Digits 0-9: Android 7..16.
  if (id >= LogicalKeyboardKey.keyA.keyId && id <= LogicalKeyboardKey.keyZ.keyId) return 29 + (id - LogicalKeyboardKey.keyA.keyId);
  if (id >= LogicalKeyboardKey.digit0.keyId && id <= LogicalKeyboardKey.digit9.keyId) return 7 + (id - LogicalKeyboardKey.digit0.keyId);
  return null;
}
