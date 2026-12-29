import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app.dart';
import '../core/guide.dart';
import '../core/remote.dart';
import 'devices.dart';
import 'link.dart';
import 'security.dart';
import 'steps.dart';
import 'theme.dart';
import 'widgets.dart';

const _bar = 'Connect away from home';

/// What Settings and Devices say about the way home.
String awayText() {
  if (engine.settings.noPublic && engine.settings.remoteMethod != 'vpn') return 'Only your home network or a VPN';
  final m = engine.settings.remoteMethod;
  if (m == 'home') return 'Only at home';
  if (m == 'vpn') return 'On: with a VPN';
  if (engine.settings.remoteAddress.isNotEmpty) return engine.gate.error ?? 'On: ${guideOf(m)?.name ?? 'your address'}';
  final by = engine.linked.where((c) => c.peer.remote != null).firstOrNull;
  return by != null ? 'On: through ${by.peer.name}' : 'Right now FluidLink only works at home';
}

bool get awayReady => engine.settings.remoteMethod.isNotEmpty || engine.linked.any((c) => c.peer.remote != null);

Future<void> openAway(BuildContext context) => Navigator.of(context).push(fade<void>(const AwayPage()));

class AwayPage extends StatefulWidget {
  const AwayPage({super.key});
  @override
  State<AwayPage> createState() => _AwayPageState();
}

class _AwayPageState extends State<AwayPage> {
  // Where someone left off is kept, so closing the guide loses nothing.
  static String? _stage; // null | method | steps | end
  static int _i = 0;
  static String _g = 'cf';
  static final _addr = TextEditingController();

  bool checking = false, ok = false;
  String? err;

  @override
  void initState() {
    super.initState();
    if (_stage == 'end') _stage = null;
    if (_addr.text.isEmpty) _addr.text = engine.settings.remoteAddress;
    final m = engine.settings.remoteMethod;
    if (_stage == null && m.isNotEmpty) _g = m;
  }

  @override
  void dispose() {
    unawaited(engine.syncGate()); // closed again if no address was saved
    super.dispose();
  }

  void _go(String? stage, {int i = 0}) => setState(() {
    _stage = stage;
    _i = i;
    ok = false;
    err = null;
  });

  Guide get guide => guideOf(_g)!;

  Future<void> _check(GuideStep s) async {
    setState(() {
      checking = true;
      err = null;
    });
    String? bad;
    if (s.check == Check.address) {
      final u = remoteUrl(_addr.text);
      if (u != null) _addr.text = '$u';
      bad = await engine.checkAddress(_addr.text);
    } else if (s.check == Check.vpn && (await engine.vpnAddresses()).isEmpty) {
      bad = 'No VPN is running on this computer yet. Open it and sign in.';
    }
    if (!mounted) return;
    setState(() {
      checking = false;
      err = bad;
      ok = bad == null;
    });
  }

  Future<void> _finish() async {
    if (!await confirmMe(context, 'Change how your devices reach this computer')) return;
    await engine.setRemote(_g, _g == 'vpn' || _g == 'home' ? '' : _addr.text);
    if (mounted) _go('end');
  }

  @override
  Widget build(BuildContext context) => Watch(builder: (context) => _build(context));

  Widget _build(BuildContext context) {
    if (engine.linked.isEmpty) {
      return StepPage(
        bar: _bar,
        title: 'Link a device first',
        text: 'Then your devices can find each other when you’re out.',
        main: Btn.p('Link a device', big: true, onTap: () => openLink(context)),
      );
    }
    if (engine.kind != 'computer') return _onPhone(context);
    return switch (_stage) {
      'method' => _method(context),
      'steps' => _step(context),
      'end' => _end(context),
      _ => StepPage(
        bar: _bar,
        title: 'Do you want to use FluidLink away from home?',
        text: 'Your devices can stay connected when you’re out. This computer stays on at home and is where they meet. It takes about 10 minutes, once.',
        main: Btn.p('Yes', big: true, onTap: () => _go('method')),
        alt: Btn.t('Not now', onTap: () => Navigator.of(context).pop()),
        children: [
          const Note(icon: Icons.lock_rounded, text: 'Everything stays locked between your own devices. Nobody in between can read it.'),
          if (awayReady) Padding(padding: const EdgeInsets.only(top: 10), child: Mut(awayText())),
        ],
      ),
    };
  }

  Widget _onPhone(BuildContext context) {
    final by = engine.linked.where((c) => c.peer.remote != null).firstOrNull;
    if (by != null) {
      return StepPage(
        bar: _bar,
        title: 'This ${engine.kind} can reach ${by.peer.name} from anywhere',
        text: 'It switches by itself between home and away. Leave ${by.peer.name} on when you go out.',
        main: Btn.p('Test the connection', big: true, onTap: () => openTest(context, by)),
      );
    }
    return StepPage(
      bar: _bar,
      title: 'Set this up on your computer',
      text: 'Use the computer that stays on at home. In FluidLink there, open Connect away from home. This ${engine.kind} picks it up by itself when they’re connected.',
      main: Btn.p('OK', big: true, onTap: () => Navigator.of(context).pop()),
    );
  }

  Widget _method(BuildContext context) {
    Widget pick(Guide g, IconData icon, [String? tag]) => Pick(icon: icon, title: g.name, sub: g.sub, tag: tag, on: _g == g.id, onTap: () => setState(() => _g = g.id));
    return StepPage(
      bar: _bar,
      title: 'How should your devices reach each other?',
      text: 'The recommended way opens nothing on your router and hides your home’s address.',
      onBack: () => _go(null),
      main: Btn.p('Continue', big: true, onTap: () => _g == 'home' ? _finish() : _go('steps')),
      children: [
        pick(guides[0], Icons.cloud_rounded, 'Recommended'),
        pick(guides[1], Icons.vpn_lock_rounded),
        More(
          open: !{'cf', 'vpn'}.contains(_g),
          children: [
            pick(guides[2], Icons.link_rounded),
            pick(guides[3], Icons.dns_rounded),
            pick(guides[4], Icons.router_rounded),
            Pick(icon: Icons.home_rounded, title: 'Only at home', sub: 'FluidLink waits until you’re back', on: _g == 'home', onTap: () => setState(() => _g = 'home')),
          ],
        ),
      ],
    );
  }

  Widget _step(BuildContext context) {
    final g = guide, s = g.steps[_i.clamp(0, g.steps.length - 1)], last = _i >= g.steps.length - 1;
    void next() => last ? unawaited(_finish()) : _go('steps', i: _i + 1);
    final needs = s.check != Check.none;
    return StepPage(
      key: ValueKey('${g.id}$_i'),
      bar: g.name,
      step: _i + 1,
      of: g.steps.length,
      title: s.title,
      text: s.text,
      onBack: () => _i == 0 ? _go('method') : _go('steps', i: _i - 1),
      main: needs && !ok
          ? Btn.p(checking ? 'Checking…' : 'Check', big: true, onTap: checking || (s.check == Check.address && _addr.text.trim().isEmpty) ? null : () => _check(s))
          : Btn.p(
              s.warn
                  ? 'I understand, continue'
                  : needs
                  ? 'Continue'
                  : 'I’ve done this',
              big: true,
              onTap: next,
            ),
      alt: s.warn
          ? Btn.t(
              'Use Cloudflare instead',
              onTap: () {
                _g = 'cf';
                _go('steps');
              },
            )
          : null,
      children: [
        if (s.warn) Note(icon: Icons.warning_rounded, tint: context.pal.warn, text: 'Most people don’t need this.'),
        if (s.where != null) StepDrawing(s.where!, s.button ?? ''),
        if (s.url != null) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: Btn(
              'Open the page',
              icon: Icons.open_in_new_rounded,
              onTap: () => launchUrl(Uri.parse(s.url!), mode: LaunchMode.externalApplication),
            ),
          ),
          const SizedBox(height: 14),
        ],
        for (final (l, v) in s.copies) CopyBox(l, v),
        if (s.check == Check.address)
          SecretField(
            label: 'Web address',
            hint: 'https://fluidlink.example.com',
            controller: _addr,
            hidden: false,
            onChanged: (_) => setState(() {
              ok = false;
              err = null;
            }),
            onSubmitted: (_) => _check(s),
          ),
        const SizedBox(height: 12),
        if (checking) const Working('Checking…'),
        if (ok)
          Note(icon: Icons.check_circle_rounded, tint: context.pal.ok, text: s.check == Check.vpn ? 'A VPN is running on this computer' : 'The address reaches this computer, and it proved who it is'),
        if (err != null) Note(icon: Icons.error_rounded, tint: context.pal.err, text: err!),
        if (g.more != null && _i == 0) Mut(g.more!),
      ],
    );
  }

  Widget _end(BuildContext context) {
    if (_g == 'home') {
      return DonePage(
        title: 'FluidLink stays at home',
        text: 'Your devices connect when they’re on the same network. You can change this any time.',
        main: Btn.p('Done', big: true, onTap: () => Navigator.of(context).pop()),
      );
    }
    final later = engine.linked.where((c) => !c.online).map((c) => c.peer.name).toList();
    return DonePage(
      title: 'You can now use FluidLink anywhere',
      text: 'Your devices switch by themselves between home and away. Leave this computer on when you go out.',
      main: Btn.p('Done', big: true, onTap: () => Navigator.of(context).pop()),
      alt: Btn.t('Link a device', onTap: () => openLink(context)),
      children: [
        if (engine.settings.noPublic && _g != 'vpn')
          Note(icon: Icons.warning_rounded, tint: context.pal.warn, text: '“Never use a public address” is on, so this computer won’t use this for its own connections. Turn it off in Security.'),
        if (later.isNotEmpty) Note(icon: Icons.info_rounded, text: '${later.join(', ')} will learn the way home the next time it connects at home.'),
        const SizedBox(height: 10),
        const Note(icon: Icons.info_rounded, text: 'Controlling the phone’s screen still needs your home network or a USB cable.'),
      ],
    );
  }
}

/// An original drawing of the page to look for, with the button to press marked.
class StepDrawing extends StatelessWidget {
  final String where, button;
  const StepDrawing(this.where, this.button, {super.key});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    Widget bar(double w) => Container(
      width: w,
      height: 8,
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(color: pal.line, borderRadius: BorderRadius.circular(4)),
    );
    return Semantics(
      label: 'Drawing: the $button button on the page $where',
      image: true,
      excludeSemantics: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: pal.s1,
          border: Border.all(color: pal.line),
          borderRadius: BorderRadius.circular(pal.r2),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: pal.s2,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.public_rounded, size: 16, color: pal.mut),
                  const SizedBox(width: 8),
                  Expanded(child: Mut(where, size: 13)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [bar(130), bar(90), bar(110)]),
                  ),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      border: Border.all(color: pal.warn, width: 2.5),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 170),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(color: pal.p, borderRadius: BorderRadius.circular(18)),
                      child: Text(
                        button,
                        style: TextStyle(color: pal.onP, fontWeight: FontWeight.w600, fontSize: 13.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "What's going wrong?"
class HelpPage extends StatelessWidget {
  const HelpPage({super.key});
  @override
  Widget build(BuildContext context) => StepPage(
    bar: 'Help',
    wide: true,
    title: 'What’s going wrong?',
    children: [
      for (final (q, a, label, to) in troubles)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Box(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            child: More(
              label: q,
              children: [
                Mut(a, size: 15),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Btn.p(
                    label,
                    small: true,
                    onTap: () {
                      final c = engine.selected;
                      unawaited(switch (to) {
                        'security' => Navigator.of(context).push(fade<void>(const SecurityPage())),
                        'devices' => Navigator.of(context).push(fade<void>(const DevicesPage())),
                        'test' when c != null => openTest(context, c),
                        'test' => openLink(context),
                        _ => openAway(context),
                      });
                    },
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
    ],
  );
}
