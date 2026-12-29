// The 0.5-style window_manager API is what this app uses on all three desktops.
// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/legacy.dart';

import '../app.dart';
import '../core/engine.dart';
import '../core/util.dart';
import '../mirror/manager.dart';
import '../mirror/mirror_view.dart';
import '../mirror/phone_share.dart';
import '../mirror/scrcpy.dart';
import 'layout.dart';
import 'screen_switches.dart';
import 'share_phone.dart';
import 'shell.dart';
import 'steps.dart';
import 'theme.dart';
import 'widgets.dart';

final mirrors = Mirrors(engine);

class ScreenPage extends StatefulWidget {
  const ScreenPage({super.key});
  @override
  State<ScreenPage> createState() => _ScreenPageState();
}

class _ScreenPageState extends State<ScreenPage> {
  AdbState? state;
  String? _for;
  bool checking = false;

  @override
  void initState() {
    super.initState();
    engine.addListener(_maybeCheck);
    _maybeCheck();
  }

  @override
  void dispose() {
    engine.removeListener(_maybeCheck);
    super.dispose();
  }

  void _maybeCheck() {
    final c = engine.selected;
    if (c != null && c.peer.id != _for) {
      _for = c.peer.id;
      _check();
    }
  }

  Future<void> _check() async {
    final c = engine.selected;
    if (c == null || !isDesktop) return;
    setState(() => checking = true);
    final s = await mirrors.stateFor(c);
    if (mounted)
      setState(() {
        state = s;
        checking = false;
      });
  }

  @override
  Widget build(BuildContext context) => Watch(
    also: mirrors,
    builder: (context) {
      final c = engine.selected;
      if (c == null) return const Empty(icon: Icons.cast_rounded, title: 'No device linked yet', text: 'Link a phone, tablet or computer first.');
      if (!isDesktop) {
        if (Platform.isAndroid && !c.peer.phoneLike) return SharePhone(conn: c);
        return const Empty(
          icon: Icons.cast_rounded,
          title: 'Screens are shown on computers',
          text: 'Open FluidLink on your computer to see and control this phone’s screen. Showing another device’s screen on a phone is coming later.',
        );
      }
      if (!c.peer.phoneLike) {
        return Empty(
          icon: Icons.desktop_windows_rounded,
          title: 'Controlling ${c.peer.name} is coming later',
          text: 'For now FluidLink shows and controls Android phones, tablets and TVs. Seeing and controlling another computer is planned.',
        );
      }
      final live = mirrors.sessions[c.peer.id];
      if (live != null && live.status != 'ended' && live.status != 'failed') return _Live(conn: c, session: live);
      return _Start(conn: c, adb: state == AdbState.ready, last: live);
    },
  );
}

/// Before sharing: one button. The phone does the asking.
class _Start extends StatelessWidget {
  final PeerConn conn;

  /// Set up with developer options before: it starts without asking.
  final bool adb;
  final MirrorSession? last;
  const _Start({required this.conn, required this.adb, required this.last});

  @override
  Widget build(BuildContext context) {
    final c = conn, name = c.peer.name, l = last;
    final can = adb || c.can('screenShare');
    final again = l != null;
    final why = l is PhoneShare ? l.endedWhy : l?.error;
    final start = Empty(
      icon: Icons.cast_rounded,
      title: !c.online && !adb
          ? '$name is offline'
          : again
          ? why ?? 'Screen sharing stopped'
          : 'See $name here',
      text: !c.online && !adb
          ? 'Open FluidLink on the phone and it connects by itself.'
          : !can
          ? 'Update FluidLink on the phone first. Then its screen shows here with one tap, without developer options.'
          : adb
          ? 'Use it with your mouse and keyboard. The phone shows that it’s being shared.'
          : 'The phone asks you to allow it: tap Show, then Share screen. No developer options. Sharing stops when the phone locks.',
      actions: [
        if (adb || (c.online && can)) Btn.p(again ? 'Start again' : 'Start', icon: Icons.cast_rounded, onTap: () => unawaited(adb ? mirrors.begin(c) : mirrors.startShare(c))),
        Btn.t('Apps in their own windows', onTap: () => openAppWindowsSetup(c)),
      ],
    );
    // Whether the phone can see this computer is decided here, on this computer.
    if (!engine.host.pc.available) return start;
    return SingleChildScrollView(
      padding: pagePad(context),
      child: Readable(max: 560, child: Column(children: [start, ScreenSwitches(c)])),
    );
  }
}

/// The phone asks the person there; this waits.
class _Waiting extends StatelessWidget {
  final PeerConn conn;
  const _Waiting(this.conn);
  @override
  Widget build(BuildContext context) => Empty(
    icon: Icons.phonelink_ring_rounded,
    title: 'Tap Show on the phone',
    text: 'Then tap Share screen. Android asks this each time, so nobody can watch your phone without you.',
    actions: [Btn('Cancel', onTap: () => mirrors.stop(conn))],
  );
}

/// The longer setup with developer options, only for what Android allows no other way.
void openAppWindowsSetup(PeerConn c) => navKey.currentState?.push(fade<void>(AppWindowsPage(c)));

class AppWindowsPage extends StatefulWidget {
  final PeerConn conn;
  const AppWindowsPage(this.conn, {super.key});
  @override
  State<AppWindowsPage> createState() => _AppWindowsPageState();
}

class _AppWindowsPageState extends State<AppWindowsPage> {
  AdbState? state;
  bool checking = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() => checking = true);
    final s = await mirrors.stateFor(widget.conn);
    if (mounted) {
      setState(() {
        state = s;
        checking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: mirrors,
    builder: (context, _) => StepPage(
      bar: 'Apps in their own windows',
      title: 'Open one phone app in its own window',
      text: 'The phone stays free while the app runs here, and you can see the phone while it’s locked. Android only allows this through its developer options, so it needs a longer setup. Showing and controlling the phone doesn’t need it.',
      wide: true,
      children: [_Setup(conn: widget.conn, state: state, checking: checking, failed: null, onCheck: _check)],
    ),
  );
}

class _Setup extends StatefulWidget {
  final PeerConn conn;
  final AdbState? state;
  final bool checking;
  final MirrorSession? failed;
  final VoidCallback onCheck;
  const _Setup({required this.conn, required this.state, required this.checking, required this.failed, required this.onCheck});
  @override
  State<_Setup> createState() => _SetupState();
}

class _SetupState extends State<_Setup> {
  final addr = TextEditingController(), code = TextEditingController(), connectAddr = TextEditingController();
  bool busy = false;

  Future<void> _run(Future<void> Function() f) async {
    setState(() => busy = true);
    try {
      await f();
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
    if (mounted) setState(() => busy = false);
    widget.onCheck();
  }

  @override
  void initState() {
    super.initState();
    if (widget.conn.host != null && !widget.conn.remote) addr.text = '${widget.conn.host}:';
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final c = widget.conn;
    final st = widget.state;
    if (widget.checking && st == null) return const Center(child: CircularProgressIndicator());
    final steps = <Widget>[];
    if (widget.failed?.status == 'failed') {
      steps.add(Note(icon: Icons.error_outline_rounded, tint: pal.err, text: widget.failed!.error ?? 'Screen sharing stopped.'));
      steps.add(const SizedBox(height: 12));
    }
    switch (st) {
      case AdbState.noTools:
        steps.addAll([
          Box(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'One-time setup',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: pal.ink),
                ),
                const SizedBox(height: 6),
                const Mut(
                  'Apps in their own windows use Android’s own debugging bridge (adb). FluidLink downloads Google’s official Android platform tools (about 7 MB) into its own folder. Nothing is installed system-wide.',
                  size: 14,
                ),
                const SizedBox(height: 12),
                if (mirrors.downloading)
                  LinearProgressIndicator(value: mirrors.progress == 0 ? null : mirrors.progress)
                else
                  Btn.p('Download platform tools', icon: Icons.download_rounded, onTap: () => _run(mirrors.downloadTools)),
                if (mirrors.downloadError != null) Padding(padding: const EdgeInsets.only(top: 8), child: Mut(mirrors.downloadError!)),
              ],
            ),
          ),
        ]);
      case AdbState.unauthorized:
        steps.add(
          Empty(
            icon: Icons.phonelink_lock_rounded,
            title: 'Check your phone',
            text: 'Allow this computer on ${c.peer.name}: tap “Always allow from this computer”, then Allow.',
            actions: [Btn('I allowed it', onTap: widget.onCheck)],
          ),
        );
      case AdbState.ready:
        steps.add(
          Empty(
            icon: Icons.cast_rounded,
            title: 'It’s set up',
            text: 'Open any of the phone’s apps in its own window from the Apps page.',
            actions: [
              Btn.p(
                'Go to Apps',
                icon: Icons.apps_rounded,
                onTap: () {
                  shell.go(Place.apps);
                  Navigator.of(context).pop();
                },
              ),
              Btn(
                'Open the whole screen',
                icon: Icons.open_in_new_rounded,
                onTap: () => mirrors.openWindow(c.peer, label: c.peer.name),
              ),
            ],
          ),
        );
      default:
        steps.addAll([
          Text(
            'Turn on developer options on ${c.peer.name}',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: pal.ink),
          ),
          const SizedBox(height: 4),
          const Mut('You do this once.', size: 14),
          const SizedBox(height: 12),
          Box(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.wifi_rounded, color: pal.p2),
                    const SizedBox(width: 10),
                    Text(
                      'Over Wi-Fi (Android 11 and later)',
                      style: TextStyle(fontWeight: FontWeight.w600, color: pal.ink),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Mut(
                  '1. On the phone: Settings › About phone › tap Build number 7 times.\n2. Settings › System › Developer options › Wireless debugging › turn it on.\n3. Tap “Pair device with pairing code” and type what it shows here.',
                  size: 14,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    SizedBox(
                      width: 240,
                      child: Field(label: 'IP address and port', controller: addr, hint: '192.168.1.20:37123'),
                    ),
                    SizedBox(
                      width: 140,
                      child: Field(label: 'Pairing code', controller: code, hint: '123456', keyboard: TextInputType.number),
                    ),
                    Btn.p('Pair', onTap: busy ? null : () => _run(() => mirrors.pairWireless(c, addr.text, code.text))),
                  ],
                ),
                const SizedBox(height: 10),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text('Already paired? Connect by address', style: TextStyle(color: pal.ink, fontSize: 14)),
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      children: [
                        SizedBox(
                          width: 240,
                          child: Field(label: 'IP address and port (on the Wireless debugging screen)', controller: connectAddr, hint: '192.168.1.20:41055'),
                        ),
                        Btn('Connect', onTap: busy ? null : () => _run(() => mirrors.connectWireless(connectAddr.text))),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Box(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.usb_rounded, color: pal.p2),
                    const SizedBox(width: 10),
                    Text(
                      'With a USB cable',
                      style: TextStyle(fontWeight: FontWeight.w600, color: pal.ink),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Mut('Turn on Developer options › USB debugging, plug the phone in, and allow this computer when the phone asks.', size: 14),
                const SizedBox(height: 10),
                Btn(widget.checking ? 'Looking…' : 'Look again', icon: Icons.refresh_rounded, onTap: widget.checking ? null : widget.onCheck),
              ],
            ),
          ),
          if (Platform.isLinux)
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Mut('Linux: if the phone isn’t found over USB, your system may need Android udev rules (the android-udev-rules package).', size: 13),
            ),
        ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: steps);
  }
}

class _Live extends StatefulWidget {
  final PeerConn conn;
  final MirrorSession session;
  const _Live({required this.conn, required this.session});
  @override
  State<_Live> createState() => _LiveState();
}

class _LiveState extends State<_Live> {
  bool screenOff = false;

  /// The same video player whatever is around it: a new one would lose the picture for a moment.
  final _view = GlobalKey();

  @override
  void initState() {
    super.initState();
    widget.session.onPhoneClipboard = (t) => Clipboard.setData(ClipboardData(text: t));
  }

  List<(IconData, String, VoidCallback)> _tools(MirrorSession s) => [
    if (s.canControl) ..._controls(s),
    (Icons.fullscreen_rounded, 'Full screen', () => openFullScreen(context, s, widget.conn.peer.name)),
    (Icons.open_in_new_rounded, 'Open as a window', () => mirrors.moveToWindow(widget.conn)),
  ];

  List<(IconData, String, VoidCallback)> _controls(MirrorSession s) => [
    (Icons.arrow_back_rounded, 'Back', s.back),
    (Icons.circle_outlined, 'Home', s.home),
    (Icons.crop_square_rounded, 'Recents', s.recents),
    if (s.overAdb) (Icons.screen_rotation_rounded, 'Rotate', s.rotate),
    (Icons.volume_down_rounded, 'Vol −', () => s.key(AKey.volDown)),
    (Icons.volume_up_rounded, 'Vol +', () => s.key(AKey.volUp)),
    (Icons.notifications_rounded, 'Notifications', s.notificationsPanel),
    (
      Icons.content_paste_rounded,
      'Paste',
      () async {
        final d = await Clipboard.getData(Clipboard.kTextPlain);
        if (d?.text != null) s.setClipboard(d!.text!, paste: true);
      },
    ),
    if (s.overAdb)
      (
        screenOff ? Icons.mobile_friendly_rounded : Icons.mobile_off_rounded,
        screenOff ? 'Screen on' : 'Screen off',
        () {
          setState(() => screenOff = !screenOff);
          s.setScreenPower(!screenOff);
        },
      ),
    if (s.overAdb) (Icons.power_settings_new_rounded, 'Power', () => s.key(AKey.power)),
  ];

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final s = widget.session;
    final shape = context.shape;
    final side = shape.twoPane && shape != WindowShape.medium;
    final tools = _tools(s);
    final toolGrid = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final t in tools)
          SizedBox(
            width: side ? 104 : 86,
            child: Box(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              color: pal.s2,
              radius: 14,
              onTap: t.$3,
              child: Column(
                children: [
                  Icon(t.$1, color: pal.ink),
                  const SizedBox(height: 4),
                  Text(
                    t.$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: pal.ink),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
    final info = Wrap(
      spacing: 12,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Dot(color: pal.ok),
            const SizedBox(width: 6),
            Text(
              'Live',
              style: TextStyle(color: pal.ink, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        Mut(
          !s.overAdb
              ? widget.conn.link
              : widget.conn.peer.adbSerial?.contains(':') == true
              ? 'Wi-Fi'
              : 'USB cable',
        ),
        if (s.videoW > 0) Mut('${s.videoW}×${s.videoH}'),
      ],
    );
    final view = Padding(
      padding: const EdgeInsets.all(6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: MirrorView(key: _view, session: s, onFullScreen: () => openFullScreen(context, s, widget.conn.peer.name), onNoControl: () => snack(context, 'Turn on control to click here')),
      ),
    );
    final panel = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        info,
        const SizedBox(height: 10),
        toolGrid,
        const SizedBox(height: 10),
        if (s.canControl)
          const Mut(
            'Click and scroll to use the phone. Right-click is Back. Your keyboard types on the phone; Ctrl+V pastes from this computer and Ctrl+C copies to it. Press F11 or use Full screen for a bigger view.',
            size: 13,
          ),
        const SizedBox(height: 6),
        Btn.t('Stop sharing', icon: Icons.stop_circle_outlined, onTap: () => mirrors.stop(widget.conn)),
      ],
    );
    if (s.waiting) return _Waiting(widget.conn);
    final body = side
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: view),
              SizedBox(
                width: 360,
                child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(8, 8, 18, 18), child: panel),
              ),
            ],
          )
        : Column(
            children: [
              Expanded(child: view),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: shape.short ? 64 : 230),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                  scrollDirection: shape.short ? Axis.horizontal : Axis.vertical,
                  child: shape.short
                      ? Row(
                          children: [for (final t in tools) IconBtn(t.$1, tip: t.$2, onTap: t.$3)],
                        )
                      : panel,
                ),
              ),
            ],
          );
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.f11): () => openFullScreen(context, s, widget.conn.peer.name)},
      child: Column(
        children: [
          if (!s.canControl && s.status == 'live')
            Container(
              color: pal.pc,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                children: [
                  Icon(Icons.visibility_rounded, color: pal.p2, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('You can look, but not click yet.', style: TextStyle(color: pal.ink)),
                  ),
                  const SizedBox(width: 8),
                  Btn('Turn on control', small: true, onTap: () => _askControl(s)),
                ],
              ),
            ),
          Expanded(child: body),
        ],
      ),
    );
  }

  Future<void> _askControl(MirrorSession s) async {
    if (s is! PhoneShare) return;
    try {
      await s.askControl();
      if (mounted) snack(context, 'Look at the phone: it shows the switch');
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }
}

/// The device's screen on a black background, scaled to fit, with a small floating toolbar.
/// Esc or F11 leaves it.
Future<void> openFullScreen(BuildContext context, MirrorSession s, String name, {VoidCallback? asWindow}) async {
  if (isDesktop) await windowManager.setFullScreen(true);
  if (!context.mounted) return;
  await Navigator.of(context).push(fade(FullScreenMirror(session: s, name: name, asWindow: asWindow)));
  if (isDesktop) await windowManager.setFullScreen(false);
}

class FullScreenMirror extends StatefulWidget {
  final MirrorSession session;
  final String name;
  final VoidCallback? asWindow;
  const FullScreenMirror({super.key, required this.session, required this.name, this.asWindow});
  @override
  State<FullScreenMirror> createState() => _FullScreenMirrorState();
}

class _FullScreenMirrorState extends State<FullScreenMirror> {
  bool bar = true;
  Timer? _hide;

  void _show() {
    if (!bar) setState(() => bar = true);
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => bar = false);
    });
  }

  @override
  void initState() {
    super.initState();
    _show();
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    void exit() => Navigator.of(context).maybePop();
    final items = <(IconData, String, VoidCallback)>[
      (Icons.arrow_back_rounded, 'Back', s.back),
      (Icons.circle_outlined, 'Home', s.home),
      (Icons.crop_square_rounded, 'Recents', s.recents),
      if (s.overAdb) (Icons.screen_rotation_rounded, 'Rotate', s.rotate),
      (Icons.keyboard_rounded, 'Keyboard: just type', () {}),
      if (widget.asWindow != null) (Icons.open_in_new_rounded, 'Open as a window', widget.asWindow!),
      (Icons.fullscreen_exit_rounded, 'Exit full screen (Esc)', exit),
    ];
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.f11): exit, const SingleActivator(LogicalKeyboardKey.escape, shift: true): exit},
      child: Scaffold(
        backgroundColor: Colors.black,
        body: MouseRegion(
          onHover: (_) => _show(),
          child: Stack(
            children: [
              Positioned.fill(
                child: MirrorView(session: s, onExit: exit),
              ),
              AnimatedPositioned(
                duration: context.layoutAnim,
                top: bar ? 14 : -70,
                left: 0,
                right: 0,
                child: Center(
                  child: Material(
                    color: const Color(0xE6202228),
                    borderRadius: BorderRadius.circular(999),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Text(
                              widget.name,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                            ),
                          ),
                          for (final i in items)
                            IconButton(
                              tooltip: i.$2,
                              onPressed: i.$3,
                              icon: Icon(i.$1, color: Colors.white),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
