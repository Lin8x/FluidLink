import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../core/client.dart';
import '../core/clip.dart';
import '../core/engine.dart';
import 'layout.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> ringDevice(BuildContext context, PeerConn c) async {
  try {
    final r = await c.post('/v1/ring', {'on': true});
    if (!context.mounted) return;
    final there = await showSheet<bool>(context, (_) => RingSheet(conn: c, notice: r is! Map || r['notice'] != false));
    if (there != true) await c.post('/v1/ring', {'on': false});
  } catch (e) {
    if (context.mounted) snack(context, '$e');
  }
}

/// "… is ringing". Closes by itself, with true, when it is stopped on the other device.
class RingSheet extends StatefulWidget {
  final PeerConn conn;

  /// The other device shows a notification that stops it.
  final bool notice;
  const RingSheet({super.key, required this.conn, required this.notice});
  @override
  State<RingSheet> createState() => _RingSheetState();
}

class _RingSheetState extends State<RingSheet> {
  StreamSubscription? _sub;

  @override
  void initState() {
    super.initState();
    _sub = widget.conn.changes.where((e) => e['type'] == 'ring' && e['on'] == false).listen((_) {
      // Not while it is already closing: that would close the page behind it.
      if (mounted && ModalRoute.of(context)?.isCurrent == true) Navigator.of(context).pop(true);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.conn.peer.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetTitle('$name is ringing'),
        Mut(widget.notice ? 'It rings at full volume, even on silent, until you stop it here or on the device.' : 'It rings at full volume, even on silent, until you stop it here.', size: 15),
        if (!widget.notice) ...[
          const SizedBox(height: 12),
          Note(
            icon: Icons.notifications_off_rounded,
            tint: context.pal.warn,
            text: widget.conn.peer.os.toLowerCase() == 'android'
                ? 'Notifications from FluidLink are off on $name, so it can’t be stopped there. Open FluidLink on it and tap Turn on.'
                : 'Notifications from FluidLink are off on $name, so it can’t be stopped there. Allow them in its notification settings.',
          ),
        ],
        const SizedBox(height: 16),
        Btn.p('Stop ringing', big: true, onTap: () => Navigator.of(context).pop()),
      ],
    );
  }
}

class ToolsPage extends StatefulWidget {
  const ToolsPage({super.key});
  @override
  State<ToolsPage> createState() => _ToolsPageState();
}

class _ToolsPageState extends State<ToolsPage> {
  final link = TextEditingController();
  final clip = TextEditingController();
  Map media = {};
  String? _mediaFor;

  Future<void> _loadMedia(PeerConn c) async {
    _mediaFor = c.peer.id;
    try {
      final m = await c.get('/v1/media') as Map;
      if (mounted) setState(() => media = m);
    } catch (_) {}
  }

  Future<void> _mediaAct(PeerConn c, String a) async {
    try {
      final m = await c.post('/v1/media', {'action': a}) as Map;
      if (mounted) setState(() => media = m);
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) => Watch(
    builder: (context) {
      final c = engine.selected;
      if (c == null) return const Empty(icon: Icons.widgets_rounded, title: 'No device linked yet');
      if (!c.online)
        return Empty(
          icon: Icons.cloud_off_rounded,
          title: '${c.peer.name} is offline',
          text: 'Its tools come back when it does.',
          actions: [Btn('Reconnect', onTap: c.poke)],
        );
      if (_mediaFor != c.peer.id && c.peer.phoneLike) {
        _mediaFor = c.peer.id;
        afterBuild(() => _loadMedia(c));
      }
      final pal = context.pal;
      final cols = context.shape.twoPane ? 2 : 1;
      final cards = <Widget>[
        Box(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _h(context, Icons.ring_volume_rounded, 'Find ${c.peer.name}'),
              const Mut('Rings at full volume, even on silent.'),
              const SizedBox(height: 10),
              Btn.p('Ring it', icon: Icons.volume_up_rounded, onTap: () => ringDevice(context, c)),
            ],
          ),
        ),
        ClipboardCard(conn: c),
        Box(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _h(context, Icons.link_rounded, 'Send a link'),
              const Mut('Opens on the device right away.'),
              const SizedBox(height: 10),
              Field(label: 'Web address', controller: link, hint: 'https://…', keyboard: TextInputType.url),
              const SizedBox(height: 8),
              Btn(
                'Open on ${c.peer.name}',
                icon: Icons.open_in_new_rounded,
                onTap: () async {
                  var u = link.text.trim();
                  if (!u.startsWith('http')) u = 'https://$u';
                  try {
                    await c.post('/v1/open', {'url': u});
                    if (context.mounted) snack(context, 'Opened on ${c.peer.name}');
                  } catch (e) {
                    if (context.mounted) snack(context, '$e');
                  }
                },
              ),
            ],
          ),
        ),
        if (c.peer.phoneLike)
          Box(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _h(context, Icons.music_note_rounded, 'Media'),
                Text(
                  media['title']?.toString().isNotEmpty == true ? '${media['title']}' : 'Nothing playing',
                  style: TextStyle(fontWeight: FontWeight.w600, color: pal.ink),
                ),
                Mut([media['artist'], media['app']].where((x) => x != null && '$x'.isNotEmpty).join(' · ')),
                const SizedBox(height: 8),
                Row(
                  children: [
                    IconBtn(Icons.skip_previous_rounded, tip: 'Previous', onTap: () => _mediaAct(c, 'previous')),
                    IconBtn(media['playing'] == true ? Icons.pause_rounded : Icons.play_arrow_rounded, tip: 'Play or pause', onTap: () => _mediaAct(c, 'playpause')),
                    IconBtn(Icons.skip_next_rounded, tip: 'Next', onTap: () => _mediaAct(c, 'next')),
                    IconBtn(Icons.volume_down_rounded, tip: 'Volume down', onTap: () => _mediaAct(c, 'voldown')),
                    IconBtn(Icons.volume_up_rounded, tip: 'Volume up', onTap: () => _mediaAct(c, 'volup')),
                  ],
                ),
              ],
            ),
          ),
        Box(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _h(context, Icons.battery_5_bar_rounded, 'Battery and storage'),
              Text(
                c.battery == null ? 'No battery' : '${c.battery}%${c.charging ? ', charging' : ''}',
                style: TextStyle(fontWeight: FontWeight.w600, color: pal.ink, fontSize: 18),
              ),
              if (c.battery != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: LinearProgressIndicator(value: c.battery! / 100, color: c.battery! < 20 ? pal.err : pal.ok),
                ),
              Mut(c.free > 0 ? '${(c.free / (1 << 30)).toStringAsFixed(1)} GB free' : ''),
            ],
          ),
        ),
      ];
      return ListView(
        padding: pagePad(context),
        children: [
          Readable(
            child: LayoutBuilder(
              builder: (ctx, box) {
                final w = (box.maxWidth - (cols - 1) * 12) / cols;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [for (final k in cards) SizedBox(width: w, child: k)],
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Readable(child: Mut('Phone as webcam, hotspot, calls, touchpad and presenter remote are coming in a later version.', size: 13)),
        ],
      );
    },
  );

  Widget _h(BuildContext context, IconData i, String t) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        Icon(i, color: context.pal.p2),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            t,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: context.pal.ink),
          ),
        ),
      ],
    ),
  );
}

/// Send this device's clipboard to one device, choose how it syncs with that device, and see
/// what's arrived. Modelled on Universal Clipboard, KDE Connect and Phone Link.
class ClipboardCard extends StatelessWidget {
  final PeerConn conn;
  const ClipboardCard({super.key, required this.conn});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final c = conn;
    final s = engine.settings;
    final mode = engine.clipModeOf(c.peer);
    return Box(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                Icon(Icons.content_paste_rounded, color: pal.p2),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Clipboard',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: pal.ink),
                  ),
                ),
                Tooltip(
                  message: 'Sync clipboard (all devices)',
                  child: Switch(
                    value: s.shareClipboard,
                    onChanged: (v) {
                      s.shareClipboard = v;
                      engine.save();
                    },
                  ),
                ),
              ],
            ),
          ),
          Mut(s.shareClipboard ? 'With ${c.peer.name}: ${mode.hint.toLowerCase()}.' : 'Automatic sync is off for every device. Send by hand:'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final m in ClipMode.values) Pill(m.label, on: mode == m, onTap: s.shareClipboard || m == ClipMode.off ? () => engine.setClipMode(c.peer, m) : null)],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Btn.p('Send clipboard to ${c.peer.name}', icon: Icons.send_rounded, onTap: () => sendClipboardTo(context, c)),
              Btn(
                'Get ${c.peer.name}’s clipboard',
                icon: Icons.download_rounded,
                onTap: () async {
                  try {
                    final r = await c.get('/v1/clip') as Map;
                    final t = '${r['text'] ?? ''}';
                    if (t.isEmpty) {
                      if (context.mounted) snack(context, '${c.peer.name}’s clipboard is empty, or it can’t be read right now (Android shares it only while FluidLink is open there)');
                      return;
                    }
                    await Clipboard.setData(ClipboardData(text: t));
                    if (context.mounted) snack(context, 'Copied from ${c.peer.name}');
                  } catch (e) {
                    if (context.mounted) snack(context, '$e');
                  }
                },
              ),
            ],
          ),
          if (c.peer.phoneLike) ...[
            const SizedBox(height: 10),
            const Mut(
              'On the phone, copies go out from the FluidLink notification (Send clipboard), the Quick Settings tile, or Share › FluidLink. Android lets apps read the clipboard only while they’re open.',
              size: 12.5,
            ),
          ],
          if (s.clipHistory && engine.clipHistory.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Recent',
              style: TextStyle(fontWeight: FontWeight.w700, color: pal.mut, fontSize: 13),
            ),
            for (final i in engine.clipHistory.take(5))
              Tile(
                icon: i.png != null ? Icons.image_rounded : Icons.notes_rounded,
                title: i.preview,
                sub: i.from.isEmpty ? 'Copied here' : 'From ${i.from}',
                trailing: IconBtn(
                  Icons.content_copy_rounded,
                  tip: 'Copy again',
                  onTap: () async {
                    if (i.text != null) await Clipboard.setData(ClipboardData(text: i.text!));
                    if (context.mounted) snack(context, 'Copied');
                  },
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Sends this device's clipboard to [c] (Tools, the device card, the palette, Ctrl+Shift+C).
Future<void> sendClipboardTo(BuildContext context, PeerConn c) async {
  try {
    final item = await clips.current();
    if (item == null) throw PeerError('The clipboard is empty');
    await engine.sendClip(c, item);
    if (context.mounted) snack(context, 'Clipboard sent to ${c.peer.name}', icon: Icons.content_paste_go_rounded);
  } catch (e) {
    if (context.mounted) snack(context, '$e');
  }
}
