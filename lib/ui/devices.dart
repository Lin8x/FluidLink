import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../core/engine.dart';
import '../core/store.dart';
import '../core/util.dart';
import 'away.dart';
import 'home.dart';
import 'link.dart';
import 'security.dart';
import 'steps.dart';
import 'theme.dart';
import 'widgets.dart';

String routeText(PeerConn c) =>
    c.online ? 'Connected through: ${c.link == 'Wi-Fi' ? 'Home network' : c.link}' : 'Not connected${c.peer.lastSeen == null ? '' : ' · seen ${agoText(c.peer.lastSeen!)}'}';

/// Every linked device.
class DevicesPage extends StatelessWidget {
  const DevicesPage({super.key});
  @override
  Widget build(BuildContext context) => Watch(
    builder: (context) => StepPage(
      bar: 'Linked devices',
      wide: true,
      title: 'Linked devices',
      main: Btn.p('Link a device', big: true, onTap: () => openLink(context)),
      children: const [SameDevice(), DeviceList()],
    ),
  );
}

class DeviceList extends StatelessWidget {
  const DeviceList({super.key});
  @override
  Widget build(BuildContext context) => Watch(
    builder: (context) => Box(
      padding: const EdgeInsets.all(4),
      child: Column(
        children: [
          Tile(icon: deviceIcon(engine.kind, osName), title: '${engine.settings.deviceName} (this device)', sub: 'Software key'),
          for (final c in engine.linked)
            Tile(
              icon: deviceIcon(c.peer.kind, c.peer.os),
              title: c.peer.name,
              sub: routeText(c),
              subLines: 2,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Btn('Unlink', small: true, onTap: () => cutOff(context, c.peer)),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
              onTap: () => openDevice(context, c.peer),
            ),
        ],
      ),
    ),
  );
}

Future<void> openDevice(BuildContext context, Peer peer) => Navigator.of(context).push(fade<void>(DevicePage(peer.id)));

/// One linked device: what it is, what it may use here, and how to cut it off.
class DevicePage extends StatelessWidget {
  final String id;
  const DevicePage(this.id, {super.key});
  @override
  Widget build(BuildContext context) => Watch(
    builder: (context) {
      final c = engine.conns[id];
      if (c == null || !engine.store.peers.containsKey(id)) {
        return StepPage(
          bar: 'Linked devices',
          title: 'This device isn’t linked anymore',
          main: Btn.p('Done', big: true, onTap: () => Navigator.of(context).pop()),
        );
      }
      final p = c.peer;
      return StepPage(
        bar: 'Linked devices',
        wide: true,
        title: p.name,
        main: Btn('Unlink this ${p.kind}', big: true, kind: BtnKind.danger, icon: Icons.link_off_rounded, onTap: () => cutOff(context, p)),
        children: [
          SameDevice(only: p.id),
          Box(
            padding: const EdgeInsets.all(4),
            child: Column(
              children: [
                Tile(icon: deviceIcon(p.kind, p.os), title: 'Type', sub: '${p.os} ${p.kind}${p.model == null ? '' : ' · ${p.model}'}'),
                Tile(icon: Icons.route_rounded, title: 'Connection', sub: routeText(c)),
                Tile(icon: Icons.key_rounded, title: 'Its key', sub: 'Software key · ${groupFp(p.fingerprint).split(' ').take(4).join(' ')}'),
                if (p.approvedBy != null) Tile(icon: Icons.how_to_reg_rounded, title: 'Approved on', sub: '${p.approvedBy}${p.linkedAt == null ? '' : ' · ${dayText(p.linkedAt!)}'}'),
                Tile(icon: Icons.schedule_rounded, title: 'Last seen', sub: c.online ? 'Now' : (p.lastSeen == null ? 'Not yet' : agoText(p.lastSeen!))),
              ],
            ),
          ),
          Sec('What it can use on this device'),
          PermsCard(conn: c),
          Box(
            padding: const EdgeInsets.all(4),
            child: Column(
              children: [
                Tile(
                  icon: Icons.edit_rounded,
                  title: 'Rename',
                  onTap: () async {
                    final n = await askText(context, 'Rename ${p.name}', initial: p.name);
                    if (n != null) await engine.rename(p, n);
                  },
                ),
                Tile(icon: Icons.network_check_rounded, title: 'Test connection', sub: 'Check every part', onTap: () => openTest(context, c)),
                Tile(icon: Icons.gpp_bad_rounded, title: 'Lost device', sub: 'Cut it off now', onTap: () => cutOff(context, p, lost: true)),
              ],
            ),
          ),
        ],
      );
    },
  );
}

/// "Is this the same phone?", when a device that just linked looks like one that was linked before.
/// Shows nothing otherwise. [only] limits it to one device.
class SameDevice extends StatelessWidget {
  final String? only;
  const SameDevice({super.key, this.only});
  @override
  Widget build(BuildContext context) => Watch(
    builder: (context) {
      for (final c in engine.linked) {
        if (only != null && c.peer.id != only) continue;
        final p = c.peer, old = engine.lookalike(p);
        if (old == null) continue;
        final pal = context.pal, seen = old.lastSeen == null ? '' : ' (last connected ${agoText(old.lastSeen!)})';
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Box(
            color: mix(pal.p, pal.s1, .14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    'Is this the same ${p.kind} as before?',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: pal.ink),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'You linked ${old.name == p.name ? 'a ${old.kind} with this name' : '${old.name}, which looks like this one,'} before$seen. '
                  'If it’s the same one, it keeps that name and those settings, and the old link stops working.',
                  style: TextStyle(color: pal.ink, height: 1.35),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Btn.p(
                      'Yes, it’s the same',
                      onTap: () async {
                        final name = old.name;
                        await engine.joinSame(p, old);
                        if (context.mounted) snack(context, '$name is one device again', icon: Icons.check_rounded);
                      },
                    ),
                    Btn('No, keep both', onTap: () => engine.keepBoth(p, old)),
                  ],
                ),
              ],
            ),
          ),
        );
      }
      return const SizedBox();
    },
  );
}

/// Removes a device after saying what that does.
Future<void> cutOff(BuildContext context, Peer p, {bool lost = false}) async {
  final others = engine.linked.length > 1;
  final yes = await showSheet<bool>(
    context,
    (s) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetTitle(lost ? 'Did you lose ${p.name}?' : 'Unlink ${p.name}?'),
        Mut(lost ? 'FluidLink cuts it off right away. You can link it again if you find it.' : 'You can link it again later.', size: 15),
        const SizedBox(height: 10),
        const Tile(icon: Icons.link_off_rounded, title: 'It loses access now', sub: 'Even if someone has it unlocked', subLines: 2),
        const Tile(icon: Icons.key_rounded, title: 'Its key stops working', sub: 'Every other device has its own key, so nothing else changes', subLines: 2),
        if (lost && others) const Tile(icon: Icons.devices_rounded, title: 'Do this on your other devices too', sub: 'Each device keeps its own links', subLines: 2),
        if (lost) const Mut('Photos and texts already saved on it stay on it.'),
        const SizedBox(height: 14),
        Btn(lost ? 'Cut it off' : 'Unlink', big: true, kind: BtnKind.danger, onTap: () => Navigator.of(s).pop(true)),
        const SizedBox(height: 6),
        Btn.t('Cancel', onTap: () => Navigator.of(s).pop(false)),
      ],
    ),
  );
  if (yes != true || !context.mounted || !await confirmMe(context, 'Unlink ${p.name}')) return;
  final done = engine.unlink(p);
  if (context.mounted) snack(context, lost ? '${p.name} is cut off' : '${p.name} is unlinked', icon: Icons.check_rounded);
  await done;
}

Future<void> openTest(BuildContext context, PeerConn c) => Navigator.of(context).push(fade<void>(TestPage(c)));

/// Tries every way to reach a device and says plainly what works.
class TestPage extends StatefulWidget {
  final PeerConn conn;
  const TestPage(this.conn, {super.key});
  @override
  State<TestPage> createState() => _TestPageState();
}

class _TestPageState extends State<TestPage> {
  final rows = <TestRow>[];
  bool done = false;
  StreamSubscription<TestRow>? sub;

  @override
  void initState() {
    super.initState();
    _run();
  }

  void _run() {
    rows.clear();
    done = false;
    unawaited(sub?.cancel());
    sub = engine.test(widget.conn).listen((r) => mounted ? setState(() => rows.add(r)) : null, onDone: () => mounted ? setState(() => done = true) : null);
  }

  @override
  void dispose() {
    unawaited(sub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal, c = widget.conn;
    final through = rows.where((r) => r.route && r.ok == true).firstOrNull;
    return StepPage(
      bar: 'Test connection',
      wide: true,
      title: done ? 'Test finished' : 'Testing the connection to ${c.peer.name}',
      main: Btn('Test again', big: true, onTap: done ? () => setState(_run) : null),
      children: [
        if (done)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(
              liveRegion: true,
              child: through != null
                  ? Note(icon: Icons.check_circle_rounded, tint: pal.ok, text: 'Connected through: ${through.name}')
                  : Note(
                      icon: Icons.cloud_off_rounded,
                      tint: pal.err,
                      text: 'Not connected. ${c.peer.name} may be off or asleep, or there’s no way to reach it from here yet.',
                      action: Btn('Fix this', small: true, onTap: () => openAway(context)),
                    ),
            ),
          ),
        Box(
          padding: const EdgeInsets.all(4),
          child: Column(
            children: [
              for (final r in rows)
                Tile(
                  lead: Icon(switch (r.ok) {
                    true => Icons.check_circle_rounded,
                    false => Icons.error_rounded,
                    null => Icons.remove_rounded,
                  }, color: r.ok == true ? pal.ok : (r.ok == false ? pal.err : pal.mut)),
                  title: r.name,
                  sub: r.text,
                  subLines: 3,
                ),
              if (!done) const Padding(padding: EdgeInsets.symmetric(horizontal: 14), child: Working('Checking…')),
            ],
          ),
        ),
      ],
    );
  }
}
