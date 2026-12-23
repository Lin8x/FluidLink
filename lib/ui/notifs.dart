import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../core/engine.dart';
import '../core/util.dart';
import 'peer_image.dart';
import 'shell.dart';
import 'theme.dart';
import 'widgets.dart';

void showNotifSheet(BuildContext context) => showSheet(context, (c) => const SizedBox(height: 560, child: NotifPanel(inSheet: true)), maxWidth: 520);

/// Notifications from every linked device, newest first, with reply and dismiss.
class NotifPanel extends StatelessWidget {
  final bool inSheet;
  const NotifPanel({super.key, this.inSheet = false});
  @override
  Widget build(BuildContext context) => Watch(
    builder: (context) {
      final pal = context.pal;
      final list = engine.allNotifs;
      final noAccess = engine.conns.values.where((c) => c.online && c.can('notifications') && c.status['notifAccess'] == false).toList();
      return Container(
        color: inSheet ? null : pal.s1.withValues(alpha: .55),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Notifications',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: pal.ink),
                    ),
                  ),
                  if (!inSheet) IconBtn(Icons.close_rounded, tip: 'Close', onTap: () => shell.toggleNotifs(false)),
                ],
              ),
            ),
            for (final c in noAccess)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Note(icon: Icons.notifications_off_rounded, tint: pal.warn, text: 'Allow notification access in FluidLink on ${c.peer.name} to see them here.'),
              ),
            Expanded(
              child: list.isEmpty
                  ? const Empty(icon: Icons.notifications_none_rounded, title: 'No notifications', text: 'New ones from your phone show up here.')
                  : ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, i) => NotifCard(n: list[i]),
                    ),
            ),
          ],
        ),
      );
    },
  );
}

class NotifCard extends StatefulWidget {
  final RemoteNotif n;
  const NotifCard({super.key, required this.n});
  @override
  State<NotifCard> createState() => _NotifCardState();
}

class _NotifCardState extends State<NotifCard> {
  bool replying = false;
  final reply = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final n = widget.n;
    final c = engine.conns[n.peerId];
    final icon = c?.online == true && c!.host != null ? c.url('/v1/appicon', {'pkg': n.pkg}) : null;
    return Box(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) AppIcon(conn: c!, pkg: n.pkg, size: 20) else Icon(Icons.apps_rounded, size: 18, color: pal.mut),
              const SizedBox(width: 8),
              Expanded(child: Mut('${n.app} · ${c?.peer.name ?? ''} · ${timeText(n.when)}', size: 12, lines: 1)),
              IconBtn(
                Icons.close_rounded,
                tip: 'Dismiss on the phone',
                onTap: () => c
                    ?.post('/v1/notifs/dismiss', {'key': n.key})
                    .then((_) {
                      c.notifs.remove(n);
                      engine.notifyListeners();
                    })
                    .catchError((_) {}),
              ),
            ],
          ),
          if (n.title.isNotEmpty)
            Text(
              n.title,
              style: TextStyle(fontWeight: FontWeight.w600, color: pal.ink),
            ),
          if (n.text.isNotEmpty) Text(n.text, style: TextStyle(color: pal.ink, height: 1.35)),
          if (n.canReply && !replying)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Btn('Reply', small: true, icon: Icons.reply_rounded, onTap: () => setState(() => replying = true)),
            ),
          if (replying)
            Padding(
              padding: const EdgeInsets.only(top: 8, right: 6),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: reply,
                      autofocus: true,
                      onSubmitted: (_) => _send(c),
                      decoration: const InputDecoration(hintText: 'Reply…', isDense: true),
                    ),
                  ),
                  IconBtn(Icons.send_rounded, tip: 'Send', onTap: () => _send(c)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _send(PeerConn? c) async {
    if (c == null || reply.text.trim().isEmpty) return;
    try {
      await c.post('/v1/notifs/reply', {'key': widget.n.key, 'text': reply.text});
      if (mounted) {
        snack(context, 'Replied');
        setState(() {
          replying = false;
          reply.clear();
        });
      }
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }
}

/// An Android app's icon, fetched from the phone (cached by the image cache).
class AppIcon extends StatelessWidget {
  final PeerConn conn;
  final String pkg;
  final double size;
  const AppIcon({super.key, required this.conn, required this.pkg, this.size = 52});
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(size * .28),
      child: Image(
        image: PeerImage(conn, '/v1/appicon', {'pkg': pkg}),
        width: size,
        height: size,
        gaplessPlayback: true,
        errorBuilder: (c, _, _) => Container(
          color: context.pal.s2,
          child: Icon(Icons.android_rounded, size: size * .6, color: context.pal.mut),
        ),
      ),
    ),
  );
}
