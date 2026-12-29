import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../core/engine.dart';
import '../core/native.dart';
import 'steps.dart';
import 'theme.dart';
import 'widgets.dart';

/// Listens for the pages Android asks FluidLink to open: "Turn on control" after the first
/// share, or when the computer asked for it.
class PhonePages {
  static StreamSubscription<Map>? _sub;
  static bool _open = false;

  static void start() {
    if (!Platform.isAndroid || _sub != null) return;
    _sub = Native.events.listen((e) {
      if (e['type'] == 'openPage') _take();
    });
    afterBuild(_take);
    unawaited(engine.host.screen.refresh().catchError((_) {}));
  }

  static Future<void> _take() async {
    if (await Native.call<String>('openPage') == 'control') openControl();
  }

  static void openControl() {
    final nav = navKey.currentState;
    if (nav == null || _open || engine.host.screen.control) return;
    _open = true;
    nav.push(fade<void>(const ControlPage())).whenComplete(() => _open = false);
  }
}

/// On the phone: share its screen with the selected computer, and the control switch.
class SharePhone extends StatelessWidget {
  final PeerConn conn;
  const SharePhone({super.key, required this.conn});

  @override
  Widget build(BuildContext context) {
    final sc = engine.host.screen;
    return ListenableBuilder(
      listenable: sc,
      builder: (context, _) {
        final name = conn.peer.name;
        final mine = sc.sharing && sc.peer == conn.peer.id;
        return SingleChildScrollView(
          padding: pagePad(context),
          child: Readable(
            max: 560,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Box(
                  padding: const EdgeInsets.all(4),
                  child: Column(
                    children: [
                      Tile(icon: Icons.cast_rounded, title: 'Show the screen', sub: mine ? 'Sharing now' : 'Asks you each time'),
                      SwitchTile(
                        icon: Icons.touch_app_rounded,
                        title: 'Control the phone',
                        sub: sc.control ? 'On. Works while the screen is shared' : 'Off',
                        value: sc.control,
                        onChanged: (on) => on ? PhonePages.openControl() : unawaited(Native.call('controlOff').catchError((_) => null)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (sc.sharing)
                  Btn('Stop sharing', icon: Icons.stop_circle_outlined, kind: BtnKind.danger, big: true, onTap: () => unawaited(sc.stop()))
                else
                  Btn.p(
                    'Share my screen with $name',
                    icon: Icons.cast_rounded,
                    big: true,
                    onTap: !conn.online
                        ? null
                        : () async {
                            try {
                              await sc.offer(conn.peer.id);
                            } catch (_) {} // they said no, which needs no message
                          },
                  ),
                const SizedBox(height: 10),
                Mut(conn.online ? 'Sharing stops when the phone locks.' : '$name is offline.', size: 14, align: TextAlign.center),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The way to the one switch that lets the computer click and type.
class ControlPage extends StatefulWidget {
  /// Shown at the step for apps Android blocks at first (for tests).
  final bool blocked;
  const ControlPage({super.key, this.blocked = false});
  @override
  State<ControlPage> createState() => _ControlPageState();
}

class _ControlPageState extends State<ControlPage> with WidgetsBindingObserver {
  late bool blocked = widget.blocked;
  String went = ''; // the settings page they are at: switch | info

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    engine.host.screen.addListener(_on);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    engine.host.screen.removeListener(_on);
    super.dispose();
  }

  void _on() {
    if (mounted && engine.host.screen.control) Navigator.of(context).pop();
  }

  @override
  Future<void> didChangeAppLifecycleState(AppLifecycleState s) async {
    if (s != AppLifecycleState.resumed || went.isEmpty) return;
    final from = went;
    went = '';
    await engine.host.screen.refresh();
    if (!mounted || engine.host.screen.control) return;
    if (from == 'info') {
      // Allowed there: straight on to the switch.
      await _switch();
    } else {
      setState(() => blocked = true);
    }
  }

  Future<void> _switch() async {
    went = 'switch';
    await Native.call('controlSwitch');
  }

  Future<void> _info() async {
    went = 'info';
    await Native.call('appInfo');
  }

  Future<void> _later() async {
    Navigator.of(context).pop();
    await Native.call('controlLater');
  }

  Widget _pic(List<Widget> rows) => Box(
    padding: const EdgeInsets.all(10),
    child: Column(
      children: [
        for (final (i, r) in rows.indexed) ...[if (i > 0) const SizedBox(height: 8), Box(padding: const EdgeInsets.all(2), color: context.pal.s2, child: r)],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final id = engine.host.screen.peer;
    final name = engine.store.peers[id]?.name ?? engine.selected?.peer.name ?? 'your computer';
    if (blocked) {
      return StepPage(
        bar: 'Control',
        title: 'Android needs one more OK',
        text: 'If Android said “Restricted setting”, it does this for apps that weren’t installed from an app store. You do it once.',
        onBack: () => setState(() => blocked = false),
        main: Btn.p('Open FluidLink’s app page', big: true, onTap: _info),
        alt: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Btn.t('Try the switch again', onTap: _switch),
            Btn.t('Just show the screen', onTap: _later),
          ],
        ),
        children: [
          _pic(const [
            Tile(icon: Icons.more_vert_rounded, title: '1. Tap the three dots', sub: 'At the top right of the next screen', subLines: 2),
            Tile(icon: Icons.lock_open_rounded, title: '2. Tap “Allow restricted settings”', sub: 'Then unlock with your PIN or finger', subLines: 2),
          ]),
          const SizedBox(height: 14),
          const Mut('Then press Back. FluidLink takes you to the switch again.', size: 15),
        ],
      );
    }
    return StepPage(
      bar: 'Control',
      title: 'Let $name click and type too?',
      text: 'You turn on one switch, once. On the next screen, tap FluidLink control and switch it on.',
      main: Btn.p('Open the switch', big: true, onTap: _switch),
      alt: Btn.t('Just show the screen', onTap: _later),
      children: [
        _pic([
          const Tile(lead: FlIco(size: 30), title: 'FluidLink control', sub: 'Off', trailing: Icon(Icons.chevron_right_rounded)),
          const IgnorePointer(
            child: SwitchTile(icon: Icons.toggle_on_rounded, title: 'Use FluidLink control', value: true),
          ),
        ]),
        const SizedBox(height: 14),
        const Mut('Android shows a strong warning, because this switch lets an app tap for you. FluidLink uses it only while you share your screen with a linked computer.', size: 15),
        const SizedBox(height: 8),
        const Mut('If Android says “Restricted setting”, tap OK and come back here.', size: 15),
      ],
    );
  }
}
