import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/engine.dart';
import 'core/updates.dart';
import 'ui/layout.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

final engine = Engine();
final updates = Updater(engine);
final navKey = GlobalKey<NavigatorState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();

Route<T> fade<T>(Widget page) => PageRouteBuilder<T>(
  pageBuilder: (_, _, _) => page,
  transitionDuration: const Duration(milliseconds: 200),
  reverseTransitionDuration: const Duration(milliseconds: 160),
  transitionsBuilder: (_, a, _, child) => FadeTransition(
    opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
    child: child,
  ),
);

class FluidApp extends StatefulWidget {
  const FluidApp({super.key});
  @override
  State<FluidApp> createState() => _FluidAppState();
}

class _FluidAppState extends State<FluidApp> with WidgetsBindingObserver {
  Object? _pairShown;
  Timer? _clipTimer;
  String _lastClip = '';
  bool _front = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    engine.addListener(_onEngine);
    engine.onClip = (c, text) {
      _lastClip = text;
      Clipboard.setData(ClipboardData(text: text));
    };
    engine.host.onRemoteClip = (text) {
      _lastClip = text;
      Clipboard.setData(ClipboardData(text: text));
    };
    _watchClipboard();
    unawaited(updates.maybeCheck());
  }

  /// The clipboard is read only while FluidLink is in front (Android allows nothing else), and
  /// checked when it comes to the front, so nothing runs while it's hidden.
  void _watchClipboard() {
    _clipTimer?.cancel();
    if (!_front) return;
    _readClip();
    _clipTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) => _readClip());
  }

  Future<void> _readClip() async {
    if (!engine.settings.shareClipboard) return;
    try {
      final d = await Clipboard.getData(Clipboard.kTextPlain);
      final t = d?.text ?? '';
      if (t.isNotEmpty && t != _lastClip) {
        _lastClip = t;
        engine.localClip(t);
      }
    } catch (_) {}
  }

  @override
  void didChangePlatformBrightness() => setState(() {});

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    _front = s == AppLifecycleState.resumed;
    _watchClipboard();
    if (_front) {
      engine.discovery.search();
      for (final c in engine.conns.values) {
        c.poke();
      }
    }
  }

  void _onEngine() {
    if (!mounted) return;
    setState(() {});
    final ctx = navKey.currentContext;
    if (ctx == null) return;
    final pp = engine.pairPrompt;
    if (pp != null && _pairShown != pp) {
      _pairShown = pp;
      _showPair(ctx, pp);
    }
  }

  Future<void> _showPair(BuildContext ctx, PairPrompt pp) async {
    final yes = await showSheet<bool>(ctx, dismissible: false, (c) {
      final pal = c.pal;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetTitle('Link ${pp.name}?'),
          const Mut('Check that it shows the same code.', size: 15),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(
              pp.code,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 46, fontWeight: FontWeight.w600, letterSpacing: 2, color: pal.ink, fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ),
          Mut('You choose what it can use (photos, files, notifications, texts, clipboard) in FluidLink on this ${engine.kind == 'computer' ? 'computer' : engine.kind}.', size: 14),
          const SizedBox(height: 16),
          Btn.p('Link', big: true, onTap: () => Navigator.of(c).pop(true)),
          const SizedBox(height: 8),
          Btn.t('Not this one', onTap: () => Navigator.of(c).pop(false)),
        ],
      );
    });
    if (!pp.answer.isCompleted) pp.answer.complete(yes == true);
    if (yes == true && ctx.mounted) snack(ctx, 'Linked with ${pp.name}', icon: Icons.link_rounded);
  }

  @override
  void dispose() {
    _clipTimer?.cancel();
    engine.removeListener(_onEngine);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = Pal.from(engine.settings.theme, MediaQuery.platformBrightnessOf(context));
    return PalScope(
      pal: pal,
      child: MaterialApp(
        title: 'FluidLink',
        debugShowCheckedModeBanner: false,
        navigatorKey: navKey,
        scaffoldMessengerKey: messengerKey,
        theme: pal.theme(),
        builder: (context, child) => PalScope(
          pal: pal,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(pal.textScale)),
            child: AdaptiveLayout(child: child!),
          ),
        ),
        home: const Shell(),
      ),
    );
  }
}

/// Rebuilds when the engine (or something else) changes.
class Watch extends StatelessWidget {
  final Listenable? also;
  final WidgetBuilder builder;
  const Watch({super.key, this.also, required this.builder});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: also == null ? engine : Listenable.merge([engine, also]), builder: (c, _) => builder(c));
}
