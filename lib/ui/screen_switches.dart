// The 0.5-style window_manager API is what this app uses on all three desktops.
// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:window_manager/legacy.dart';

import '../app.dart';
import '../core/engine.dart';
import '../core/native.dart';
import '../core/pc_screen.dart';
import '../core/util.dart';
import 'security.dart';
import 'share_phone.dart';
import 'widgets.dart';

/// What [conn] may do with this device's own screen. The same switches on phones and computers,
/// and each device decides only about itself.
class ScreenSwitches extends StatelessWidget {
  final PeerConn conn;
  const ScreenSwitches(this.conn, {super.key});

  Future<void> _set(BuildContext context, String what, bool on) async {
    final p = conn.peer.perms, pc = engine.host.pc;
    // A phone that controls this computer could otherwise give itself more.
    if (pc.frozen && (what == 'askFirst' ? !on : on)) {
      snack(context, 'While a phone is connected, you can only take access away');
      return;
    }
    if (what == 'askFirst' && !on && !await confirmMe(context, 'Let ${conn.peer.name} connect when nobody is here')) return;
    if (what == 'control' && Platform.isAndroid) {
      final sc = engine.host.screen;
      if (on && !sc.control) PhonePages.openControl();
      p.control = on;
      await engine.screenPerms(conn.peer);
      // Nobody may tap anymore: Android's own switch goes off with it.
      if (!on && sc.control && engine.store.peers.values.every((o) => o.phoneLike || !o.perms.control)) unawaited(Native.call('controlOff').catchError((_) => null));
      return;
    }
    p.set(what, on);
    await engine.screenPerms(conn.peer);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([engine, engine.host.screen, engine.host.pc]),
    builder: (context, _) {
      final p = conn.peer.perms, name = conn.peer.name, phone = Platform.isAndroid;
      final control = p.control && (!phone || engine.host.screen.control);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Sec(phone ? 'This phone’s screen' : 'This PC’s screen'),
          Box(
            padding: const EdgeInsets.all(4),
            child: Column(
              children: [
                SwitchTile(
                  icon: p.screen ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                  title: '$name can see it',
                  sub: p.screen ? 'On' : 'Off. Nothing is shown',
                  value: p.screen,
                  onChanged: (on) => _set(context, 'screen', on),
                ),
                SwitchTile(
                  icon: Icons.touch_app_rounded,
                  title: '$name can control it',
                  sub: !control
                      ? 'Look only'
                      : phone
                      ? 'Taps and typing'
                      : 'Mouse and keyboard',
                  value: p.screen && control,
                  onChanged: p.screen ? (on) => _set(context, 'control', on) : null,
                ),
                if (!phone)
                  SwitchTile(
                    icon: Icons.front_hand_rounded,
                    title: 'Ask here first',
                    sub: p.askFirst ? 'Someone at this PC has to allow it' : 'Off. $name can connect when nobody is here',
                    value: p.screen && p.askFirst,
                    onChanged: p.screen ? (on) => _set(context, 'askFirst', on) : null,
                  ),
              ],
            ),
          ),
          if (phone) const Padding(padding: EdgeInsets.only(top: 8), child: Mut('Android always asks you before it shows this phone.', size: 14)),
        ],
      );
    },
  );
}

/// The question on this computer. It closes by itself when the phone gives up.
class PcAskSheet extends StatefulWidget {
  final PcAsk ask;
  const PcAskSheet(this.ask, {super.key});
  @override
  State<PcAskSheet> createState() => _PcAskSheetState();
}

class _PcAskSheetState extends State<PcAskSheet> {
  @override
  void initState() {
    super.initState();
    engine.host.pc.addListener(_on);
  }

  @override
  void dispose() {
    engine.host.pc.removeListener(_on);
    super.dispose();
  }

  void _on() {
    if (!mounted || engine.host.pc.ask == widget.ask) return;
    // Once: another pop while this closes would take the page behind it.
    engine.host.pc.removeListener(_on);
    Navigator.of(context).pop();
  }

  void _say(PcAnswer a) {
    if (!widget.ask.answer.isCompleted) widget.ask.answer.complete(a);
  }

  Future<void> _always(String name) async {
    if (await confirmMe(context, 'Let $name connect when nobody is here')) _say(PcAnswer.always);
  }

  @override
  Widget build(BuildContext context) {
    final peer = engine.store.peers[widget.ask.peer];
    final name = peer?.name ?? 'A linked phone';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetTitle('$name wants to use this PC'),
        Mut('It will see this screen${peer?.perms.control ?? false ? ' and can click and type' : ', but not click'}. You can stop it at any time.', size: 15),
        const SizedBox(height: 14),
        Btn.p('Allow this time', big: true, onTap: () => _say(PcAnswer.once)),
        const SizedBox(height: 8),
        Btn('Always allow $name', big: true, onTap: () => _always(name)),
        const SizedBox(height: 8),
        const Mut('Always allow lets you connect when nobody is at this PC.', size: 14, align: TextAlign.center),
        const SizedBox(height: 4),
        Btn.t('Don’t allow', onTap: () => _say(PcAnswer.no)),
      ],
    );
  }
}

/// Shows the question whenever a phone asks, with FluidLink's window in front.
class PcAsks {
  static PcAsk? _shown;
  static void start() => engine.host.pc.addListener(_on);
  static void stop() => engine.host.pc.removeListener(_on);

  static void _on() {
    final a = engine.host.pc.ask;
    if (a == null || a == _shown) return;
    _shown = a;
    unawaited(_show(a));
  }

  static Future<void> _show(PcAsk a) async {
    if (isDesktop) {
      try {
        if (await windowManager.isMinimized()) await windowManager.restore();
        await windowManager.show();
        await windowManager.focus();
      } catch (_) {}
    }
    final ctx = navKey.currentContext;
    if (ctx == null || !ctx.mounted || engine.host.pc.ask != a) return;
    await showSheet<void>(ctx, (_) => PcAskSheet(a), dismissible: false);
    // Closed some other way (Escape): not allowed.
    if (!a.answer.isCompleted) a.answer.complete(PcAnswer.no);
  }
}
