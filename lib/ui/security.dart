import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../core/lock.dart';
import 'away.dart';
import 'steps.dart';
import 'theme.dart';
import 'widgets.dart';

String get _device => engine.kind == 'computer' ? 'computer' : engine.kind;

/// The dots and number pad. A keyboard works too.
class PinPad extends StatefulWidget {
  final String value;
  final ValueChanged<String> onChanged;
  final VoidCallback onDone;
  final bool enabled;
  const PinPad({super.key, required this.value, required this.onChanged, required this.onDone, this.enabled = true});
  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  void _key(String k) {
    if (!widget.enabled) return;
    final v = widget.value;
    if (k == 'x') {
      if (v.isNotEmpty) widget.onChanged(v.substring(0, v.length - 1));
    } else if (v.length < 12) {
      widget.onChanged('$v$k');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal, n = widget.value.length;
    return Focus(
      autofocus: true,
      onKeyEvent: (_, e) {
        if (e is KeyUpEvent) return KeyEventResult.ignored;
        if (e.logicalKey == LogicalKeyboardKey.backspace) {
          _key('x');
        } else if (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter) {
          if (e is! KeyDownEvent || n < 4) return KeyEventResult.ignored;
          widget.onDone();
        } else if (e.character != null && RegExp(r'^\d$').hasMatch(e.character!)) {
          _key(e.character!);
        } else {
          return KeyEventResult.ignored;
        }
        return KeyEventResult.handled;
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            liveRegion: true,
            label: '$n digits typed',
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Wrap(
                spacing: 12,
                children: [
                  for (var i = 0; i < (n < 4 ? 4 : n); i++)
                    Container(
                      width: 15,
                      height: 15,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < n ? pal.p : Colors.transparent,
                        border: Border.all(color: i < n ? pal.p : pal.mut, width: 2),
                      ),
                    ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 264,
            child: GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.5,
              children: [
                for (final k in ['1', '2', '3', '4', '5', '6', '7', '8', '9', '', '0', 'x'])
                  if (k.isEmpty)
                    const SizedBox()
                  else
                    Semantics(
                      button: true,
                      label: k == 'x' ? 'Delete' : k,
                      excludeSemantics: true,
                      onTap: () => _key(k),
                      child: Material(
                        color: k == 'x' ? Colors.transparent : pal.s2,
                        shape: const StadiumBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          canRequestFocus: false,
                          onTap: () => _key(k),
                          child: Center(
                            child: k == 'x'
                                ? Icon(Icons.backspace_rounded, color: pal.mut)
                                : Text(
                                    k,
                                    style: TextStyle(fontSize: 23, fontWeight: FontWeight.w500, color: pal.ink),
                                  ),
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Fingerprint or face first where Android offers it, then the PIN or password.
class _Prove extends StatefulWidget {
  final String why;
  final Future<bool> Function(String value) check;
  final VoidCallback onOk;
  final String button;
  const _Prove({required this.why, required this.check, required this.onOk, required this.button});
  @override
  State<_Prove> createState() => _ProveState();
}

class _ProveState extends State<_Prove> {
  AppLock get lock => engine.lock;
  late bool touched = !lock.biometrics;
  final pass = TextEditingController();
  String pin = '';
  String? err;
  bool busy = false;
  Timer? tick;

  @override
  void initState() {
    super.initState();
    if (!touched) afterBuild(_touch);
    _watchWait();
  }

  @override
  void dispose() {
    tick?.cancel();
    pass.dispose();
    super.dispose();
  }

  void _watchWait() {
    if (lock.wait > Duration.zero && tick == null) {
      tick = Timer.periodic(const Duration(seconds: 1), (t) {
        if (lock.wait == Duration.zero) {
          t.cancel();
          tick = null;
        }
        if (mounted) setState(() {});
      });
    }
  }

  Future<void> _touch() async {
    final ok = await lock.touch(widget.why);
    if (mounted) setState(() => touched = ok);
  }

  Future<void> _go() async {
    final v = lock.isPin ? pin : pass.text;
    if (busy || v.length < 4 || lock.wait > Duration.zero) return;
    setState(() => busy = true);
    final ok = await widget.check(v);
    if (!mounted) return;
    setState(() {
      busy = false;
      pin = '';
      pass.clear();
      err = ok ? null : 'That isn’t your ${lock.isPin ? 'PIN' : 'password'}. Try again.';
    });
    _watchWait();
    if (ok) widget.onOk();
  }

  @override
  Widget build(BuildContext context) {
    final w = lock.wait, secs = w.inSeconds + 1;
    if (!touched) return Btn.p('Use fingerprint or face', big: true, icon: Icons.fingerprint_rounded, onTap: _touch);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (w > Duration.zero)
          Note(icon: Icons.timer_rounded, tint: context.pal.warn, text: 'Too many wrong tries. Try again in ${secs < 90 ? '$secs seconds' : '${(secs / 60).ceil()} minutes'}.')
        else if (err != null)
          Semantics(
            liveRegion: true,
            child: Note(icon: Icons.error_rounded, tint: context.pal.err, text: err!),
          ),
        if (lock.isPin)
          Center(
            child: PinPad(value: pin, onChanged: (v) => setState(() => pin = v), onDone: _go, enabled: !busy && w == Duration.zero),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: SecretField(label: 'Password', controller: pass, autofocus: true, paste: false, onSubmitted: (_) => _go(), onChanged: (_) => setState(() {})),
          ),
        const SizedBox(height: 14),
        Btn.p(busy ? 'Checking…' : widget.button, big: true, onTap: busy || w > Duration.zero || (lock.isPin ? pin.length < 4 : pass.text.isEmpty) ? null : _go),
      ],
    );
  }
}

/// Covers everything while FluidLink is locked.
class LockScreen extends StatelessWidget {
  const LockScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Scaffold(
      backgroundColor: pal.bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.lock_rounded, size: 44, color: pal.p2),
                  const SizedBox(height: 10),
                  Semantics(
                    header: true,
                    child: Text(
                      'FluidLink is locked',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: pal.ink),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _Prove(why: 'Open FluidLink', button: 'Unlock', check: engine.lock.unlock, onOk: () {}),
                  const SizedBox(height: 8),
                  Btn.t(
                    engine.lock.isPin ? 'Forgot your PIN?' : 'Forgot your password?',
                    onTap: () async {
                      final yes = await confirm(
                        context,
                        'Start over on this $_device?',
                        'This removes every link on this $_device, so nobody can get past the lock to your other devices. Your files stay. You can link your devices again afterwards.',
                        yes: 'Remove the links',
                        danger: true,
                      );
                      if (yes) await engine.forgetPin();
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks again before something risky. True right away when no PIN is set.
Future<bool> confirmMe(BuildContext context, String why) async {
  if (!engine.lock.isSet) return true;
  final ok = await showSheet<bool>(
    context,
    (c) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SheetTitle('Confirm it’s you'),
        Mut(why, size: 15),
        const SizedBox(height: 12),
        _Prove(why: why, button: 'Confirm', check: engine.lock.check, onOk: () => Navigator.of(c).pop(true)),
        const SizedBox(height: 6),
        Btn.t('Cancel', onTap: () => Navigator.of(c).pop(false)),
      ],
    ),
  );
  return ok == true;
}

/// Choose a PIN (typed twice), or a password.
Future<bool> choosePin(BuildContext context) async {
  if (!await confirmMe(context, 'Change what opens FluidLink')) return false;
  if (!context.mounted) return false;
  return await Navigator.of(context).push<bool>(fade(const PinPage())) == true;
}

class PinPage extends StatefulWidget {
  const PinPage({super.key});
  @override
  State<PinPage> createState() => _PinPageState();
}

class _PinPageState extends State<PinPage> {
  bool usePin = true, busy = false;
  String? first, err;
  String pin = '';
  final pass = TextEditingController();

  @override
  void dispose() {
    pass.dispose();
    super.dispose();
  }

  String get value => usePin ? pin : pass.text;

  void _clear() {
    pin = '';
    pass.clear();
  }

  Future<void> _next() async {
    if (busy) return;
    final v = value;
    if (first == null) {
      setState(() {
        err = AppLock.problem(v, pin: usePin);
        if (err == null) first = v;
        _clear();
      });
      return;
    }
    if (v != first) {
      setState(() {
        err = 'Those weren’t the same. Start again.';
        first = null;
        _clear();
      });
      return;
    }
    setState(() => busy = true);
    await engine.lock.set(v, pin: usePin);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final what = usePin ? 'PIN' : 'password', bio = engine.lock.biometrics ? 'with your fingerprint or face ' : '';
    return StepPage(
      bar: 'Protect FluidLink',
      step: first == null ? 1 : 2,
      of: 2,
      title: first == null ? 'Choose a $what' : 'Type the same $what again',
      text: first == null ? 'You’ll use it ${bio}to open FluidLink on this $_device. It keeps your texts and photos private.' : null,
      onBack: first == null
          ? null
          : () => setState(() {
              first = null;
              _clear();
            }),
      main: Btn.p(busy ? 'Saving…' : 'Continue', big: true, onTap: busy || value.length < 4 ? null : _next),
      alt: first != null
          ? null
          : Btn.t(
              usePin ? 'Use a password instead' : 'Use a PIN instead',
              onTap: () => setState(() {
                usePin = !usePin;
                err = null;
                _clear();
              }),
            ),
      children: [
        if (err != null)
          Semantics(
            liveRegion: true,
            child: Note(icon: Icons.error_rounded, tint: context.pal.err, text: err!),
          ),
        if (usePin) ...[
          Center(
            child: PinPad(value: pin, onChanged: (v) => setState(() => pin = v), onDone: _next),
          ),
          const SizedBox(height: 10),
          Center(child: Mut(pin.length < 4 ? '4 to 12 digits' : '${pin.length} of up to 12 digits')),
        ] else ...[
          SecretField(
            key: ValueKey(first == null),
            label: 'Password',
            hint: '12 characters or more',
            controller: pass,
            autofocus: true,
            paste: false,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _next(),
          ),
        ],
      ],
    );
  }
}

class SecurityPage extends StatelessWidget {
  const SecurityPage({super.key});
  @override
  Widget build(BuildContext context) => const StepPage(bar: 'Security', wide: true, title: 'Security', children: [SecurityCards()]);
}

/// PIN, locking and what connections may use. Shown in Settings and on its own page.
class SecurityCards extends StatelessWidget {
  const SecurityCards({super.key});
  @override
  Widget build(BuildContext context) => Watch(
    also: engine.lock,
    builder: (context) {
      final s = engine.settings, set = engine.lock.isSet;
      Future<void> change(String why, VoidCallback f) async {
        if (!await confirmMe(context, why)) return;
        f();
        await engine.save();
      }

      Widget card(List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Box(
          padding: const EdgeInsets.all(4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      );
      const times = {0: 'Right away', 5: 'After 5 minutes', 30: 'After 30 minutes'};
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          card([
            Tile(
              icon: Icons.pin_rounded,
              title: set ? 'Change your PIN or password' : 'Choose a PIN',
              sub: set
                  ? (engine.lock.biometrics ? 'Fingerprint or face and your PIN open FluidLink' : 'It opens FluidLink on this $_device')
                  : 'Keeps your texts and photos private if someone else picks it up',
              subLines: 2,
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => choosePin(context),
            ),
            if (set) ...[
              Tile(
                icon: Icons.timer_rounded,
                title: 'Lock FluidLink',
                sub: 'After you leave it',
                trailing: PopupMenuButton<int>(
                  initialValue: s.lockAfter,
                  onSelected: (v) => change('Change when FluidLink locks', () => s.lockAfter = v),
                  itemBuilder: (_) => [for (final e in times.entries) PopupMenuItem(value: e.key, child: Text(e.value))],
                  child: Padding(padding: const EdgeInsets.all(8), child: Text(times[s.lockAfter] ?? '${s.lockAfter} minutes')),
                ),
              ),
              SwitchTile(
                icon: Icons.sms_rounded,
                title: 'Hold new texts while locked',
                sub: 'Texts arrive when you unlock. Everything else keeps flowing.',
                value: s.holdTexts,
                onChanged: (v) => change('Change what happens while locked', () => s.holdTexts = v),
              ),
              Tile(icon: Icons.lock_rounded, title: 'Lock now', onTap: engine.lock.lockNow),
            ],
          ]),
          card([
            SwitchTile(
              icon: Icons.public_off_rounded,
              title: 'Never use a public address',
              sub: 'Only your home network or a VPN',
              value: s.noPublic,
              onChanged: (v) => change('Change which connections are allowed', () => engine.setNoPublic(v)),
            ),
            Tile(icon: Icons.travel_explore_rounded, title: 'Connect away from home', sub: awayText(), trailing: const Icon(Icons.chevron_right_rounded), onTap: () => openAway(context)),
          ]),
          const More(
            label: 'Technical details',
            children: [
              Mut(
                'Devices prove who they are with a certificate (ECDSA P-256) that the other side saved when you linked. Connections use TLS 1.3 from BoringSSL, with a hybrid post-quantum key exchange (X25519MLKEM768) when both sides support it, inside whatever carries them. Keys are files only your account can read, not in a secure chip. The PIN is kept as an Argon2id hash and guards the app, not the files on disk. Not independently audited.',
              ),
            ],
          ),
        ],
      );
    },
  );
}
