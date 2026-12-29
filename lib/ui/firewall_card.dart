import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../core/discovery.dart';
import '../core/firewall.dart';
import 'theme.dart';
import 'widgets.dart';

/// Whether this computer's firewall lets FluidLink in, with "Allow through firewall" (the
/// system asks for the admin password) and the command to copy if that can't run.
class FirewallCard extends StatefulWidget {
  /// Show it even when nothing is in the way ("FluidLink is allowed"), as in Settings.
  final bool always;
  const FirewallCard({super.key, this.always = false});
  @override
  State<FirewallCard> createState() => _FirewallCardState();
}

class _FirewallCardState extends State<FirewallCard> {
  FirewallState? fw;
  bool busy = false;
  String? result;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final f = await firewallState(opened: engine.settings.firewallOpened);
    if (mounted) setState(() => fw = f);
  }

  Future<void> _allow() async {
    final f = fw;
    if (f == null) return;
    setState(() {
      busy = true;
      result = null;
    });
    final r = await allowThroughFirewall(f);
    if (r == AllowResult.done) {
      engine.settings.firewallOpened = true;
      await engine.save();
      engine.discovery.search();
    }
    await _check();
    if (!mounted) return;
    setState(() {
      busy = false;
      result = switch (r) {
        AllowResult.done => 'Done: FluidLink is allowed through ${f.name}. Look again on the other device.',
        AllowResult.canceled => 'Canceled. Nothing was changed.',
        AllowResult.noTool => 'This computer can’t ask for the password from here. Run the command below in a terminal instead.',
        AllowResult.failed => 'That didn’t work. Run the command below in a terminal instead.',
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final f = fw;
    if (f == null) return const SizedBox.shrink();
    if (Platform.isMacOS) {
      return widget.always
          ? const Note(
              icon: Icons.shield_rounded,
              text: 'If macOS asks whether FluidLink may accept incoming connections, choose Allow. You can change it later in System Settings › Network › Firewall.',
            )
          : const SizedBox.shrink();
    }
    if (!f.blocking) {
      if (!widget.always && result == null) return const SizedBox.shrink();
      return Note(icon: Icons.verified_user_rounded, tint: pal.ok, text: result ?? 'Nothing on this computer blocks FluidLink’s port $kPort.');
    }
    final what = Platform.isWindows
        ? 'Windows Firewall may block FluidLink'
        : f.sure
        ? 'This computer’s firewall (${f.name}) blocks FluidLink'
        : 'This computer’s firewall (${f.name}) is on and may block FluidLink';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Note(icon: Icons.shield_rounded, tint: pal.warn, text: '$what, so other devices can’t find or reach it on port $kPort.'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Btn.p(busy ? 'Waiting for your password…' : 'Allow through firewall', icon: Icons.lock_open_rounded, small: true, onTap: busy ? null : _allow),
            Mut(Platform.isWindows ? 'Windows asks you to confirm. Private networks only.' : 'Asks for your password.', size: 12.5),
          ],
        ),
        if (result != null) Padding(padding: const EdgeInsets.only(top: 8), child: Mut(result!, size: 13)),
        const SizedBox(height: 8),
        Box(
          color: pal.s2,
          radius: 12,
          padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
          child: Row(
            children: [
              Expanded(
                child: SelectableText(
                  f.fix!,
                  style: TextStyle(fontFamily: 'monospace', fontSize: 12.5, color: pal.ink),
                ),
              ),
              IconBtn(
                Icons.content_copy_rounded,
                tip: 'Copy command',
                onTap: () {
                  Clipboard.setData(ClipboardData(text: f.fix!));
                  snack(context, 'Command copied');
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
