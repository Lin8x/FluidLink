// The 0.5-style window_manager API is what this app uses on all three desktops.
// ignore_for_file: deprecated_member_use
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/legacy.dart';

import '../core/client.dart';
import '../core/store.dart';
import '../ui/layout.dart';
import '../ui/theme.dart';
import 'adb.dart';
import 'mirror_view.dart';
import 'phone_share.dart';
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
      if (d == null && widget.app != null) throw AdbError('${peer.name} isn’t set up for apps in their own windows. Open FluidLink › Screen to set it up.');
      final q = store.settings.quality;
      final size = switch (q) {
        'sharp' => 2560,
        'smooth' => 1280,
        'saver' => 960,
        _ => 1920,
      };
      final rate = switch (q) {
        'sharp' => 16000000,
        'saver' => 2000000,
        _ => 8000000,
      };
      final MirrorSession s;
      if (d == null) {
        // Without developer options: the phone asks, unless it is already sharing with us.
        s = PhoneShare(connect: () => reachPeer(store, peer), maxSize: size, bitRate: rate, stayAwake: store.settings.keepAwake);
        _poll = Timer.periodic(const Duration(seconds: 3), (_) => _state(peer, s as PhoneShare));
      } else {
        // The virtual screen starts at the window's size, and follows it from then on.
        // A new window gets its real size only after a moment.
        for (Size? was; widget.app != null && mounted && (_area == null || was != _area);) {
          was = _area;
          await Future.delayed(const Duration(milliseconds: 250));
        }
        if (!mounted) return;
        final d0 = _sent = _wanted();
        s = MirrorSession(
          serial: d.serial,
          target: widget.app == null ? const MirrorTarget.screen() : MirrorTarget.app(widget.app, width: d0.w, height: d0.h, dpi: d0.dpi),
          maxSize: size,
          bitRate: rate,
          stayAwake: store.settings.keepAwake,
        );
      }
      s.onAppClosed = () => unawaited(s.stop().whenComplete(windowManager.close));
      s.onPhoneClipboard = (t) => Clipboard.setData(ClipboardData(text: t));
      s.addListener(() {
        if (mounted) setState(() {});
      });
      setState(() => session = s);
      await s.start();
      _follow();
    } catch (e) {
      setState(() => error = '$e');
    }
  }

  Timer? _poll;
  PeerClient? _ask;
  bool _asking = false;

  /// This window doesn't get the phone's events, so it asks whether control was switched on.
  Future<void> _state(Peer peer, PhoneShare s) async {
    if (s.status == 'ended') return _poll?.cancel();
    if (s.status != 'live' || _asking) return;
    _asking = true;
    try {
      final cl = _ask ??= await reachPeer(store, peer);
      s.onPhone(await cl.get('/v1/screen') as Map);
    } catch (_) {
      _ask?.close();
      _ask = null;
    } finally {
      _asking = false;
    }
  }

  /// Keeps the window the device's shape, and follows rotation.
  Future<void> _onSize(int w, int h) async {
    // An app's screen follows the window. Following each other, both would keep changing.
    if (widget.app != null) return;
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

  Size? _area; // where the picture goes
  ({int w, int h, int dpi})? _sent;

  ({int w, int h, int dpi}) _wanted() {
    final a = _area ?? const Size(420, 820);
    return MirrorSession.displayFor(a.width, a.height, View.of(context).devicePixelRatio);
  }

  /// An app on its own virtual screen follows the window's size.
  void _follow() {
    if (widget.app == null) return;
    _resize?.cancel();
    _resize = Timer(const Duration(milliseconds: 300), () {
      final s = session;
      if (!mounted || s == null || s.status != 'live') return;
      final d = _wanted();
      if (d.w == _sent?.w && d.h == _sent?.h) return;
      _sent = d;
      s.resizeDisplay(d.w, d.h);
    });
  }

  void _onArea(Size size) {
    if (size == _area || size.isEmpty) return;
    _area = size;
    _follow();
  }

  @override
  void onWindowClose() => session?.stop();

  @override
  void dispose() {
    windowManager.removeListener(this);
    _poll?.cancel();
    _resize?.cancel();
    _ask?.close();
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
          body: LayoutBuilder(
            builder: (_, box) {
              _onArea(Size(box.maxWidth, box.maxHeight - (full ? 0 : _bar)));
              return _body(s);
            },
          ),
        ),
        builder: (c, child) => AdaptiveLayout(child: child!),
      ),
    );
  }

  static const _bar = 40.0;

  Widget _body(MirrorSession? s) => error != null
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
                height: _bar,
                color: const Color(0xFF111216),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final (i, t, f) in <(IconData, String, VoidCallback)>[
                      (Icons.arrow_back_rounded, 'Back', s.back),
                      if (widget.app == null) (Icons.circle_outlined, 'Home', s.home),
                      if (widget.app == null) (Icons.crop_square_rounded, 'Recents', s.recents),
                      if (s.overAdb && widget.app == null) (Icons.screen_rotation_rounded, 'Rotate', s.rotate),
                      if (!s.canControl && s is PhoneShare && s.status == 'live') (Icons.touch_app_rounded, 'Turn on control on the phone', () => unawaited(s.askControl().catchError((_) {}))),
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
        );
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
