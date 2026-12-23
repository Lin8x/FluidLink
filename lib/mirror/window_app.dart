// The 0.5-style window_manager API is what this app uses on all three desktops.
// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/legacy.dart';

import '../core/store.dart';
import '../ui/layout.dart';
import '../ui/theme.dart';
import 'adb.dart';
import 'mirror_view.dart';
import 'scrcpy.dart';

/// A device's whole screen, or one of its apps, in a window of its own. FluidLink starts
/// itself again with `--mirror=<device id> [--app=<package>] [--title=<name>]` for this, so
/// each window can be pinned to the taskbar, Dock or panel like a native app.
class MirrorWindowApp extends StatefulWidget {
  final String peerId;
  final String? app;
  final String? title;
  const MirrorWindowApp({super.key, required this.peerId, this.app, this.title});
  @override
  State<MirrorWindowApp> createState() => _MirrorWindowAppState();
}

class _MirrorWindowAppState extends State<MirrorWindowApp> with WindowListener {
  final store = Store();
  MirrorSession? session;
  String? error;
  String name = 'FluidLink';
  bool full = false;
  int _w = 0, _h = 0;
  Timer? _resize;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    _start();
  }

  Future<void> _start() async {
    try {
      await store.load();
      final peer = store.peers[widget.peerId];
      if (peer == null) throw AdbError('This device isn’t linked anymore. Open FluidLink to link it again.');
      name = widget.title ?? (widget.app == null ? peer.name : widget.app!);
      await windowManager.setTitle(name);
      final devs = await Adb.devices();
      final d = devs.where((x) => x.serial == peer.adbSerial && x.ready).firstOrNull ?? (devs.where((x) => x.ready).length == 1 ? devs.firstWhere((x) => x.ready) : null);
      if (d == null) throw AdbError('${peer.name} isn’t connected for screen sharing. Open FluidLink › Screen to connect it.');
      final q = store.settings.quality;
      final s = MirrorSession(
        serial: d.serial,
        target: widget.app == null ? const MirrorTarget.screen() : MirrorTarget.app(widget.app, width: 1080, height: 1920, dpi: 400),
        maxSize: q == 'sharp'
            ? 2560
            : q == 'smooth'
            ? 1280
            : q == 'saver'
            ? 960
            : 1920,
        bitRate: q == 'sharp'
            ? 16000000
            : q == 'saver'
            ? 2000000
            : 8000000,
        stayAwake: store.settings.keepAwake,
      );
      s.onPhoneClipboard = (t) => Clipboard.setData(ClipboardData(text: t));
      s.addListener(() {
        if (mounted) setState(() {});
      });
      setState(() => session = s);
      await s.start();
      // A virtual screen starts at the window's size.
      if (widget.app != null) onWindowResized();
    } catch (e) {
      setState(() => error = '$e');
    }
  }

  /// Keeps the window the device's shape, and follows rotation.
  Future<void> _onSize(int w, int h) async {
    if (w == _w && h == _h) return;
    final first = _w == 0;
    _w = w;
    _h = h;
    await windowManager.setAspectRatio(w / h);
    if (first || (w > h) != (await windowManager.getSize()).aspectRatio > 1) {
      final cur = await windowManager.getSize();
      final longSide = cur.longestSide.clamp(480.0, 1000.0);
      final size = w > h ? Size(longSide, longSide * h / w) : Size(longSide * w / h, longSide);
      await windowManager.setSize(size);
    }
  }

  /// An app on its own virtual screen follows the window's size.
  @override
  void onWindowResized() {
    final s = session;
    if (s == null || widget.app == null) return;
    _resize?.cancel();
    _resize = Timer(const Duration(milliseconds: 300), () async {
      final size = await windowManager.getSize();
      final ratio = MediaQueryData.fromView(View.of(context)).devicePixelRatio;
      s.resizeDisplay((size.width * ratio).round() & ~7, (size.height * ratio).round() & ~7);
    });
  }

  @override
  void onWindowClose() => session?.stop();

  @override
  void dispose() {
    windowManager.removeListener(this);
    session?.stop();
    super.dispose();
  }

  Future<void> _toggleFull() async {
    full = !full;
    await windowManager.setFullScreen(full);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final pal = Pal.from(store.settingsOrDefault.theme, Brightness.dark);
    final s = session;
    return PalScope(
      pal: pal,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        title: name,
        theme: pal.theme(),
        home: Scaffold(
          backgroundColor: Colors.black,
          body: error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ),
                )
              : s == null
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    Expanded(
                      child: MirrorView(session: s, onSize: _onSize, onExit: full ? _toggleFull : null, onFullScreen: full ? null : _toggleFull),
                    ),
                    if (!full)
                      Container(
                        height: 40,
                        color: const Color(0xFF111216),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (final (i, t, f) in <(IconData, String, VoidCallback)>[
                              (Icons.arrow_back_rounded, 'Back', s.back),
                              (Icons.circle_outlined, 'Home', s.home),
                              (Icons.crop_square_rounded, 'Recents', s.recents),
                              (Icons.screen_rotation_rounded, 'Rotate', s.rotate),
                              (Icons.fullscreen_rounded, 'Full screen (F11)', _toggleFull),
                            ])
                              IconButton(
                                tooltip: t,
                                onPressed: f,
                                iconSize: 20,
                                icon: Icon(i, color: Colors.white70),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
        builder: (c, child) => AdaptiveLayout(child: child!),
      ),
    );
  }
}

extension on Store {
  // Settings are only there once load() finished.
  Settings get settingsOrDefault {
    try {
      return settings;
    } catch (_) {
      return Settings();
    }
  }
}
