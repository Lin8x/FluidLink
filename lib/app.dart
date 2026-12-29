import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'core/clip_service.dart';
import 'core/engine.dart';
import 'core/updates.dart';
import 'ui/layout.dart';
import 'ui/link.dart';
import 'ui/screen.dart';
import 'ui/screen_switches.dart';
import 'ui/security.dart';
import 'ui/share_phone.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';
import 'ui/use_pc.dart';

final engine = Engine();
final updates = Updater(engine);
final clips = ClipService(engine, (m) => messengerKey.currentState?.showSnackBar(SnackBar(content: Text(m), duration: const Duration(seconds: 3))));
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    engine.addListener(_onEngine);
    clips.start();
    PhonePages.start();
    PcAsks.start();
    engine.onPcScreen = pcUse.onEvent;
    mirrors.onOffer = (c) {
      engine.select(c.peer.id);
      shell.go(Place.screen);
      navKey.currentState?.popUntil((r) => r.isFirst);
    };
    unawaited(updates.maybeCheck());
  }

  @override
  void didChangePlatformBrightness() => setState(() {});

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    final front = s == AppLifecycleState.resumed;
    clips.setFront(front);
    // Losing focus to another window isn't leaving: only a hidden or minimised app is.
    if (front || s == AppLifecycleState.hidden || s == AppLifecycleState.paused) engine.lock.setFront(front);
    if (front) {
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
    await Navigator.of(ctx).push(fade<void>(ApprovePage(pp)));
    if (!pp.answer.isCompleted) pp.answer.complete(false);
  }

  @override
  void dispose() {
    PcAsks.stop();
    clips.dispose();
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
            child: AdaptiveLayout(
              child: ListenableBuilder(
                listenable: engine.lock,
                builder: (context, _) => Stack(
                  fit: StackFit.expand,
                  children: [
                    ExcludeFocus(
                      excluding: engine.lock.locked,
                      child: ExcludeSemantics(excluding: engine.lock.locked, child: child!),
                    ),
                    if (engine.lock.locked) HeroControllerScope.none(child: Navigator(onGenerateRoute: (_) => fade<void>(const LockScreen()))),
                  ],
                ),
              ),
            ),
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
