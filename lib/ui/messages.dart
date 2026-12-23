import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app.dart';
import '../core/engine.dart';
import '../core/util.dart';
import 'layout.dart';
import 'theme.dart';
import 'widgets.dart';

/// Texts on the phone: conversations, reading and sending. FluidMessages is recommended for
/// more (RCS-style chats, sync across devices); FluidLink hands off to it when it's installed.
class MessagesPage extends StatefulWidget {
  const MessagesPage({super.key});
  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends State<MessagesPage> {
  List<Map> threads = [];
  bool loading = false;
  String? error;
  Map? open;
  String? _for;
  bool fluidMessages = false;
  StreamSubscription<Map>? _sub;
  bool newMsg = false;
  String q = '';
  final _search = TextEditingController();
  final _listKey = GlobalKey();

  Future<void> _load(PeerConn c) async {
    _for = c.peer.id;
    await _sub?.cancel();
    _sub = c.changes.where((e) => e['type'] == 'sms').listen((_) => _load(c));
    setState(() => loading = true);
    try {
      final r = await c.get('/v1/sms/threads') as Map;
      if (!mounted) return;
      setState(() {
        threads = List<Map>.from(r['threads'] ?? const []);
        fluidMessages = r['fluidMessages'] == true;
        error = r['access'] == false ? 'access' : null;
        loading = false;
      });
    } catch (e) {
      if (mounted)
        setState(() {
          error = '$e';
          loading = false;
        });
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Watch(
    builder: (context) {
      final c = engine.selected;
      if (c == null) return const Empty(icon: Icons.chat_rounded, title: 'No device linked yet');
      if (!c.online)
        return Empty(
          icon: Icons.cloud_off_rounded,
          title: '${c.peer.name} is offline',
          text: 'Texts that arrive show up here when it’s back.',
          actions: [Btn('Reconnect', onTap: c.poke)],
        );
      if (!c.can('messages')) return Empty(icon: Icons.chat_rounded, title: '${c.peer.name} has no texts', text: 'Messages work with Android phones.');
      if (_for != c.peer.id) {
        threads = [];
        open = null;
        _for = c.peer.id;
        afterBuild(() => _load(c));
      }
      final pal = context.pal;
      if (error == 'access') {
        return Empty(
          icon: Icons.lock_rounded,
          title: 'Allow texts on ${c.peer.name}',
          text: 'Open FluidLink on the phone and allow Texts (Set up this phone). Android asks once.',
          actions: [Btn('Check again', onTap: () => _load(c))],
        );
      }
      if (error != null)
        return Empty(
          icon: Icons.error_outline_rounded,
          title: 'Couldn’t load texts',
          text: error,
          actions: [Btn('Try again', onTap: () => _load(c))],
        );
      final two = context.shape.twoPane;
      final shown = q.isEmpty ? threads : threads.where((t) => '${t['name']} ${t['address']} ${t['snippet']}'.toLowerCase().contains(q.toLowerCase())).toList();
      final list = KeyedSubtree(
        key: _listKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: SearchField(hint: 'Search texts', maxWidth: 600, controller: _search, onChanged: (v) => setState(() => q = v)),
                  ),
                  const SizedBox(width: 8),
                  IconBtn(
                    Icons.edit_rounded,
                    tip: 'New message',
                    onTap: () => setState(() {
                      newMsg = true;
                      open = null;
                    }),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: _FluidMessagesCard(installed: fluidMessages),
            ),
            Expanded(
              child: loading && threads.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : shown.isEmpty
                  ? const Empty(icon: Icons.forum_outlined, title: 'No texts yet')
                  : ListView.builder(
                      key: const PageStorageKey('threads'),
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
                      itemCount: shown.length,
                      itemBuilder: (context, i) {
                        final t = shown[i];
                        final name = '${t['name'] ?? ''}'.isEmpty ? '${t['address']}' : '${t['name']}';
                        return Tile(
                          lead: CircleAvatar(
                            backgroundColor: HSLColor.fromAHSL(1, (name.hashCode % 360).abs().toDouble(), .5, .42).toColor(),
                            child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(), style: const TextStyle(color: Colors.white)),
                          ),
                          title: name,
                          sub: '${t['snippet'] ?? ''}',
                          selected: open?['id'] == t['id'],
                          trailing: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Mut(_when(t['date']), size: 12),
                              if ((t['unread'] as num? ?? 0) > 0)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Dot(color: pal.p),
                                ),
                            ],
                          ),
                          onTap: () => setState(() {
                            open = t;
                            newMsg = false;
                          }),
                        );
                      },
                    ),
            ),
          ],
        ),
      );
      final convo = newMsg
          ? _Conversation(key: const GlobalObjectKey('convo-new'), conn: c, thread: null, onBack: () => setState(() => newMsg = false), onSent: () => _load(c))
          : open == null
          ? null
          : _Conversation(key: GlobalObjectKey('convo-${open!['id']}'), conn: c, thread: open, onBack: () => setState(() => open = null), onSent: () => _load(c));
      if (two) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: Breakpoints.listPane, child: list),
            VerticalDivider(width: 1, color: pal.line),
            Expanded(
              child: convo ?? const Empty(icon: Icons.chat_bubble_outline_rounded, title: 'Pick a conversation', text: 'Or start a new one.'),
            ),
          ],
        );
      }
      return convo ?? list;
    },
  );

  String _when(Object? ms) {
    if (ms is! num) return '';
    final t = DateTime.fromMillisecondsSinceEpoch(ms.toInt());
    return DateTime.now().difference(t).inHours < 20 ? timeText(t) : dayText(t);
  }
}

class _FluidMessagesCard extends StatelessWidget {
  final bool installed;
  const _FluidMessagesCard({required this.installed});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Box(
      color: mix(const Color(0xFF2FA84F), pal.s1, .14),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      child: Row(
        children: [
          const Ico(Icons.chat_rounded, color: Color(0xFF2FA84F), size: 34),
          const SizedBox(width: 12),
          Expanded(child: Mut(installed ? 'FluidMessages is on your phone. Open it for full chats on every device.' : 'For full chats synced to all your devices, try FluidMessages.', size: 13)),
          Btn.t(installed ? 'Open' : 'Get it', small: true, onTap: () => launchUrl(Uri.parse('https://github.com/Lin8x/FluidMessages'))),
        ],
      ),
    );
  }
}

class _Conversation extends StatefulWidget {
  final PeerConn conn;
  final Map? thread;
  final VoidCallback onBack;
  final VoidCallback onSent;
  const _Conversation({super.key, required this.conn, required this.thread, required this.onBack, required this.onSent});
  @override
  State<_Conversation> createState() => _ConversationState();
}

class _ConversationState extends State<_Conversation> {
  List<Map> msgs = [];
  final text = TextEditingController(), to = TextEditingController();
  bool sending = false;
  StreamSubscription<Map>? _sub;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
    _sub = widget.conn.changes.where((e) => e['type'] == 'sms').listen((_) => _load());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final t = widget.thread;
    if (t == null) return;
    try {
      final r = await widget.conn.get('/v1/sms/thread', {'id': '${t['id']}', 'address': '${t['address']}'}) as List;
      if (mounted) setState(() => msgs = List<Map>.from(r));
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }

  Future<void> _send() async {
    final address = widget.thread?['address']?.toString() ?? to.text.trim();
    if (text.text.trim().isEmpty || address.isEmpty) return;
    setState(() => sending = true);
    try {
      await widget.conn.post('/v1/sms/send', {'to': address, 'text': text.text});
      text.clear();
      widget.onSent();
      await Future.delayed(const Duration(milliseconds: 600));
      await _load();
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
    if (mounted) setState(() => sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final t = widget.thread;
    final name = t == null ? 'New message' : ('${t['name'] ?? ''}'.isEmpty ? '${t['address']}' : '${t['name']}');
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 12, 4),
          child: Row(
            children: [
              if (!context.shape.twoPane) IconBtn(Icons.arrow_back_rounded, tip: 'Back', onTap: widget.onBack),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  name,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: pal.ink),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (t != null) Mut('${t['address']}'),
            ],
          ),
        ),
        if (t == null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Field(label: 'To', controller: to, hint: 'Phone number', keyboard: TextInputType.phone, autofocus: true),
          ),
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            reverse: true,
            padding: const EdgeInsets.all(12),
            itemCount: msgs.length,
            itemBuilder: (context, i) {
              final m = msgs[i];
              final out = m['out'] == true;
              return Align(
                alignment: out ? Alignment.centerRight : Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 3),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(color: out ? pal.p : pal.s2, borderRadius: BorderRadius.circular(18)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SelectableText('${m['body'] ?? ''}', style: TextStyle(color: out ? pal.onP : pal.ink, height: 1.35)),
                        const SizedBox(height: 2),
                        Text(
                          m['date'] is num ? timeText(DateTime.fromMillisecondsSinceEpoch((m['date'] as num).toInt())) : '',
                          style: TextStyle(fontSize: 11, color: (out ? pal.onP : pal.mut).withValues(alpha: .8)),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: text,
                    minLines: 1,
                    maxLines: 5,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    style: TextStyle(color: pal.ink),
                    decoration: InputDecoration(
                      hintText: 'Text message',
                      filled: true,
                      fillColor: pal.s2,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                sending
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                      )
                    : IconBtn(Icons.send_rounded, tip: 'Send', onTap: _send),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
