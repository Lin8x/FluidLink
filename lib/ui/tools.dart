import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../core/engine.dart';
import 'layout.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> ringDevice(BuildContext context, PeerConn c) async {
  try {
    await c.post('/v1/ring', {'on': true});
    if (!context.mounted) return;
    await showSheet(
      context,
      (s) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetTitle('${c.peer.name} is ringing'),
          const Mut('It rings at full volume, even on silent, until you stop it here or on the device.', size: 15),
          const SizedBox(height: 16),
          Btn.p('Stop ringing', big: true, onTap: () => Navigator.of(s).pop()),
        ],
      ),
    );
    await c.post('/v1/ring', {'on': false});
  } catch (e) {
    if (context.mounted) snack(context, '$e');
  }
}

Future<void> testConnection(BuildContext context, PeerConn c) => showSheet(context, (s) {
  final steps = <(String, bool, String)>[];
  return StatefulBuilder(
    builder: (s, set) {
      return StreamBuilder<(String, bool, String)>(
        stream: engine.test(c),
        builder: (s, snap) {
          if (snap.hasData && (steps.isEmpty || steps.last != snap.data)) steps.add(snap.data!);
          final pal = s.pal;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              SheetTitle('Test connection to ${c.peer.name}'),
              for (final st in steps)
                Tile(
                  lead: Icon(st.$2 ? Icons.check_circle_rounded : Icons.cancel_rounded, color: st.$2 ? pal.ok : pal.err),
                  title: st.$1,
                  sub: st.$3,
                  subLines: 3,
                ),
              if (snap.connectionState != ConnectionState.done)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(child: CircularProgressIndicator()),
                ),
              const SizedBox(height: 8),
              Btn('Close', onTap: () => Navigator.of(s).pop()),
            ],
          );
        },
      );
    },
  );
});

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
        Box(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _h(context, Icons.content_paste_rounded, 'Clipboard'),
              Mut(engine.settings.shareClipboard ? 'Shared automatically: copy on one, paste on the other.' : 'Sharing is off in Settings. Send it by hand:'),
              const SizedBox(height: 10),
              Field(label: 'Text to send', controller: clip, maxLines: 3),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Btn(
                    'Send to ${c.peer.name}',
                    icon: Icons.send_rounded,
                    onTap: () async {
                      final t = clip.text.isNotEmpty ? clip.text : (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
                      try {
                        await c.post('/v1/clip', {'text': t});
                        if (context.mounted) snack(context, 'Copied on ${c.peer.name}');
                      } catch (e) {
                        if (context.mounted) snack(context, '$e');
                      }
                    },
                  ),
                  Btn(
                    'Get from ${c.peer.name}',
                    icon: Icons.download_rounded,
                    onTap: () async {
                      try {
                        final r = await c.get('/v1/clip') as Map;
                        final t = '${r['text'] ?? ''}';
                        await Clipboard.setData(ClipboardData(text: t));
                        clip.text = t;
                        if (context.mounted) snack(context, t.isEmpty ? 'Its clipboard is empty (Android shares it only while FluidLink is open there)' : 'Copied here');
                      } catch (e) {
                        if (context.mounted) snack(context, '$e');
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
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
