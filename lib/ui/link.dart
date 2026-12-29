import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_zxing/flutter_zxing.dart';
import 'package:qr/qr.dart';

import '../app.dart';
import '../core/discovery.dart';
import '../core/engine.dart';
import '../core/firewall.dart';
import '../core/native.dart';
import '../core/ring_notice.dart';
import '../core/store.dart';
import '../core/util.dart';
import 'devices.dart';
import 'firewall_card.dart';
import 'save.dart';
import 'security.dart';
import 'steps.dart';
import 'theme.dart';
import 'widgets.dart';

/// "Link a device": one step at a time. Phones start by scanning, computers by showing a code.
Future<void> openLink(BuildContext context) async {
  engine.discovery.search();
  await Navigator.of(context).push(fade<void>(const LinkPage()));
}

class LinkPage extends StatefulWidget {
  const LinkPage({super.key});
  @override
  State<LinkPage> createState() => _LinkPageState();
}

class _LinkPageState extends State<LinkPage> {
  String mode = isPhone ? 'scan' : 'show'; // scan | show | type
  PairAttempt? attempt;
  final _typed = GlobalKey<_TypeInState>();

  void _pair({required String host, required int port, String? fp, String? code, String name = 'the other device', String kind = 'computer'}) {
    setState(() => attempt = engine.pair(host: host, port: port, fingerprint: fp, code: code, name: name, kind: kind));
  }

  /// Reads a `fluidlink://pair?…` link (from a QR code or pasted).
  bool _fromLink(String text) {
    final u = Uri.tryParse(text.trim());
    if (u == null || u.scheme != 'fluidlink' || u.host != 'pair') return false;
    final hosts = (u.queryParameters['h'] ?? '').split(',').where((h) => h.isNotEmpty).toList();
    final port = int.tryParse(u.queryParameters['p'] ?? '') ?? kPort;
    if (hosts.isEmpty) return false;
    _pair(host: hosts.first, port: port, fp: u.queryParameters['fp'], code: u.queryParameters['c'], name: u.queryParameters['n'] ?? 'the other device');
    return true;
  }

  void _mode(String m) => setState(() => mode = m);

  @override
  Widget build(BuildContext context) {
    final a = attempt;
    if (a != null) {
      return ListenableBuilder(
        listenable: a,
        builder: (c, _) => _AttemptView(a, onBack: () => setState(() => attempt = null)),
      );
    }
    final (title, text) = switch (mode) {
      'scan' => ('Scan the code on the other device', 'On it, open FluidLink, choose Link a device, then show the code.'),
      'type' => ('Type what the other device shows', 'On it, choose Link a device, then Show the code.'),
      _ => ('Scan this with the other device', 'On it, open FluidLink and choose Link a device.'),
    };
    return StepPage(
      bar: 'Link a device',
      step: 1,
      of: 3,
      title: title,
      text: text,
      main: mode == 'type' ? Btn.p('Continue', big: true, onTap: () => _typed.currentState?._go()) : null,
      children: [
        switch (mode) {
          'scan' => _Scan(onLink: _fromLink),
          'type' => _TypeIn(key: _typed, onPair: _pair, onLink: _fromLink),
          _ => const _ShowQr(),
        },
        const SizedBox(height: 16),
        _Nearby(
          onMode: _mode,
          onPick: (d) => _pair(host: d.address, port: d.port, fp: d.fingerprint, name: d.name, kind: d.kind),
        ),
        const SizedBox(height: 8),
        More(
          children: [
            if (mode != 'scan') Tile(icon: Icons.qr_code_scanner_rounded, title: 'Scan a code', sub: isPhone ? 'With this phone’s camera' : 'Or paste its link', onTap: () => _mode('scan')),
            if (mode != 'show') Tile(icon: Icons.qr_code_2_rounded, title: 'Show a code', sub: 'The other device scans it', onTap: () => _mode('show')),
            if (mode != 'type') Tile(icon: Icons.keyboard_rounded, title: 'Type an address and code', sub: 'When there’s no camera', onTap: () => _mode('type')),
          ],
        ),
      ],
    );
  }
}

/// The 6-digit code both screens show.
class PairCode extends StatelessWidget {
  final String code;
  const PairCode(this.code, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 18),
    child: Semantics(
      label: code.split('').join(' '),
      excludeSemantics: true,
      child: Text(
        code,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 48, fontWeight: FontWeight.w600, letterSpacing: 2, color: context.pal.ink, fontFeatures: const [FontFeature.tabularFigures()]),
      ),
    ),
  );
}

/// On the device that is asked: compare the code, choose what to share, approve.
class ApprovePage extends StatefulWidget {
  final PairPrompt prompt;
  const ApprovePage(this.prompt, {super.key});
  @override
  State<ApprovePage> createState() => _ApprovePageState();
}

class _ApprovePageState extends State<ApprovePage> {
  bool matched = false, everything = true, done = false;
  PairPrompt get pp => widget.prompt;

  @override
  void initState() {
    super.initState();
    // The other side gave up, or time ran out.
    pp.answer.future.then((yes) {
      if (mounted && !yes && !done) Navigator.of(context).maybePop();
    });
  }

  void _no() {
    done = true;
    if (!pp.answer.isCompleted) pp.answer.complete(false);
    Navigator.of(context).pop();
  }

  Future<void> _yes() async {
    if (!await confirmMe(context, 'Approve ${pp.name}') || !mounted) return;
    if (pp.answer.isCompleted) {
      snack(context, 'That request ran out. Start again on ${pp.name}.');
      Navigator.of(context).pop();
      return;
    }
    if (!everything) pp.perms = Perms(notifications: false, messages: false, clipboard: false, tools: false);
    done = true;
    pp.answer.complete(true);
    unawaited(Navigator.of(context).pushReplacement(fade<void>(LinkedPage(name: pp.name, id: pp.from))));
  }

  @override
  Widget build(BuildContext context) => matched
      ? StepPage(
          bar: 'Link a device',
          step: 3,
          of: 3,
          title: 'What can you share with ${pp.name}?',
          text: 'You can change this later in Linked devices.',
          onBack: () => setState(() => matched = false),
          main: Btn.p('Approve and connect', big: true, onTap: _yes),
          children: [
            Pick(
              icon: Icons.done_all_rounded,
              title: 'Everything',
              sub: engine.kind == 'computer' ? 'Photos, files, clipboard and links' : 'Photos, files, texts, notifications and clipboard',
              tag: 'Recommended',
              on: everything,
              onTap: () => setState(() => everything = true),
            ),
            Pick(
              icon: Icons.tune_rounded,
              title: 'Photos and files only',
              sub: engine.kind == 'computer' ? 'No clipboard or links' : 'No texts, notifications or clipboard',
              on: !everything,
              onTap: () => setState(() => everything = false),
            ),
          ],
        )
      : StepPage(
          bar: 'Link a device',
          step: 2,
          of: 3,
          title: 'Do both screens show this code?',
          text: 'Look at ${pp.name}. The same code means nobody is in between.',
          onBack: _no,
          main: Btn.p('Yes, they match', big: true, onTap: () => setState(() => matched = true)),
          alt: Btn.t('No, stop', onTap: _no),
          children: [PairCode(pp.code)],
        );
}

/// "Connected", then the PIN when there isn't one yet.
class LinkedPage extends StatefulWidget {
  final String name;
  final String? id;
  const LinkedPage({super.key, required this.name, this.id});
  @override
  State<LinkedPage> createState() => _LinkedPageState();
}

class _LinkedPageState extends State<LinkedPage> {
  @override
  void initState() {
    super.initState();
    // Android's own question, once there is something to notify about: the connection, and a
    // way to stop the phone when the other device rings it.
    unawaited(Native.on ? _askToNotify() : RingNotice.ask());
  }

  Future<void> _askToNotify() async {
    try {
      if ((await Native.map('permissions'))['post'] == false) await Native.call('askPermission', {'which': 'post'});
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => Watch(
    also: engine.lock,
    builder: (context) {
      final pin = engine.lock.isSet;
      return DonePage(
        title: 'Connected',
        text: 'This ${engine.kind} and ${widget.name} are linked. They connect by themselves from now on.',
        children: [SameDevice(only: widget.id ?? '')],
        main: pin ? Btn.p('Done', big: true, onTap: () => Navigator.of(context).popUntil((r) => r.isFirst)) : Btn.p('Next: choose a PIN', big: true, onTap: () => choosePin(context)),
        alt: pin ? null : Btn.t('Later', onTap: () => Navigator.of(context).popUntil((r) => r.isFirst)),
      );
    },
  );
}

class _Nearby extends StatelessWidget {
  final void Function(Nearby d) onPick;
  final void Function(String mode) onMode;
  const _Nearby({required this.onPick, required this.onMode});
  @override
  Widget build(BuildContext context) => Watch(
    also: engine.discovery,
    builder: (context) {
      final list = engine.unlinkedNearby;
      final pal = context.pal;
      return Box(
        padding: const EdgeInsets.all(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Nearby',
                      style: TextStyle(fontWeight: FontWeight.w700, color: pal.mut, fontSize: 13),
                    ),
                  ),
                  if (engine.discovery.searching)
                    const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  else
                    Btn.t('Look again', small: true, onTap: engine.discovery.search),
                ],
              ),
            ),
            for (final d in list)
              Tile(
                icon: d.kind == 'computer' ? Icons.computer_rounded : Icons.smartphone_rounded,
                title: d.name,
                sub: '${d.os} · same network',
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => onPick(d),
              ),
            if (list.isEmpty) _NothingFound(onMode: onMode),
          ],
        ),
      );
    },
  );
}

class _ShowQr extends StatefulWidget {
  const _ShowQr();
  @override
  State<_ShowQr> createState() => _ShowQrState();
}

class _ShowQrState extends State<_ShowQr> {
  bool shown = false;
  String? link;
  List<String> addrs = [];
  Timer? _tick;

  void _show() {
    shown = true;
    _load();
    _tick = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!(engine.invite?.valid ?? false)) _load();
      if (mounted) setState(() {});
    });
  }

  Future<void> _load() async {
    final l = await engine.pairLink();
    final a = await engine.addresses();
    if (mounted)
      setState(() {
        link = l;
        addrs = a;
      });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!shown) {
      return Column(
        children: [
          Btn.p('Show the code', big: true, icon: Icons.qr_code_2_rounded, onTap: () => setState(_show)),
          const SizedBox(height: 8),
          const Mut('It’s hidden so nobody nearby can use it.', align: TextAlign.center),
        ],
      );
    }
    final pal = context.pal;
    final inv = engine.invite;
    if (link == null)
      return const Center(
        child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()),
      );
    if (engine.server.port == 0) return Note(icon: Icons.error_outline_rounded, tint: pal.err, text: 'Connections are turned off: FluidLink couldn’t open port $kPort. ${engine.server.error ?? ''}');
    if (addrs.isEmpty) return Note(icon: Icons.wifi_off_rounded, tint: pal.warn, text: 'No network address to show. Connect to Wi-Fi or a VPN first.');
    final left = inv == null ? 0 : inv.until.difference(DateTime.now()).inMinutes + 1;
    final text = 'FluidLink code\n\nAddress: ${addrs.first}:${engine.port}\nCode: ${inv?.code ?? ''}\nLink: $link\n\nWorks once, until ${timeText(inv?.until ?? DateTime.now())}.\n';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Semantics(
            label: 'Linking code to scan',
            image: true,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
              child: SizedBox.square(dimension: 220, child: QrView(link!)),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SaveRow(what: 'linking code', text: text, copy: link!, picture: () => qrPicture(link!)),
        const SizedBox(height: 10),
        Mut('Works once, for the next $left min. You still approve the device yourself.', align: TextAlign.center),
        const SizedBox(height: 8),
        More(
          label: 'Address and code',
          children: [
            CopyBox('Address', '${addrs.first}:${engine.port}'),
            if (addrs.length > 1) CopyBox('Other addresses', addrs.skip(1).map((a) => '$a:${engine.port}').join(', ')),
            CopyBox('Code', inv?.code ?? ''),
            CopyBox('This device’s key', groupFp(engine.me.fingerprint)),
          ],
        ),
      ],
    );
  }
}

String groupFp(String fp) => [for (var i = 0; i < fp.length && i < 32; i += 4) fp.substring(i, i + 4)].join(' ').toUpperCase();

/// A QR code drawn from its modules.
class QrView extends StatelessWidget {
  final String data;
  const QrView(this.data, {super.key});
  @override
  Widget build(BuildContext context) {
    final code = QrCode(payload: QrPayload.fromString(data), errorCorrectLevel: QrErrorCorrectLevel.medium);
    final img = QrImage(code);
    return CustomPaint(painter: _QrPainter(img), size: Size.infinite);
  }
}

class _QrPainter extends CustomPainter {
  final QrImage img;
  _QrPainter(this.img);
  @override
  void paint(Canvas canvas, Size size) {
    final n = img.moduleCount;
    final d = size.shortestSide / n;
    final paint = Paint()..color = Colors.black;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (img.isDark(y, x)) canvas.drawRect(Rect.fromLTWH(x * d, y * d, d + .5, d + .5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter o) => o.img != img;
}

class _Scan extends StatefulWidget {
  final bool Function(String) onLink;
  const _Scan({required this.onLink});
  @override
  State<_Scan> createState() => _ScanState();
}

class _ScanState extends State<_Scan> {
  final paste = TextEditingController();
  bool done = false;
  @override
  Widget build(BuildContext context) {
    final camera = isPhone;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (camera)
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              height: 280,
              child: ReaderWidget(
                codeFormat: Format.qrCode,
                showGallery: false,
                showToggleCamera: false,
                onScan: (code) {
                  final v = code.text;
                  if (done || v == null) return;
                  if (widget.onLink(v)) done = true;
                },
              ),
            ),
          )
        else
          const Mut('A computer can’t scan here. Copy the link on the other device and paste it below.', size: 14),
        const SizedBox(height: 12),
        SecretField(label: camera ? 'Or paste its link' : 'Its link', controller: paste, hint: 'fluidlink://pair?…', hidden: false),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: Btn.p(
            'Link',
            onTap: () {
              if (!widget.onLink(paste.text)) snack(context, 'That isn’t a FluidLink link');
            },
          ),
        ),
      ],
    );
  }
}

class _TypeIn extends StatefulWidget {
  final void Function({required String host, required int port, String? fp, String? code, String name, String kind}) onPair;
  final bool Function(String) onLink;
  const _TypeIn({super.key, required this.onPair, required this.onLink});
  @override
  State<_TypeIn> createState() => _TypeInState();
}

class _TypeInState extends State<_TypeIn> {
  final addr = TextEditingController(), code = TextEditingController(), fp = TextEditingController();

  void _go() {
    if (widget.onLink(addr.text)) return;
    var a = addr.text.trim().replaceFirst(RegExp(r'^https?://'), '');
    var port = kPort;
    final m = RegExp(r'^\[?([^\]]+?)\]?(?::(\d+))?$').firstMatch(a);
    if (m == null || a.isEmpty) {
      snack(context, 'Type an address, like 192.168.1.20 or my-pc.tail1234.ts.net:47830');
      return;
    }
    a = m.group(1)!;
    if (m.group(2) != null) port = int.parse(m.group(2)!);
    final f = fp.text.replaceAll(RegExp(r'[^0-9a-fA-F]'), '').toLowerCase();
    widget.onPair(host: a, port: port, fp: f.length == 64 ? f : null, code: code.text.trim().isEmpty ? null : code.text.trim());
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Field(label: 'Address', controller: addr, hint: '192.168.1.20 or name:port', keyboard: TextInputType.url, autofocus: true, onSubmitted: (_) => _go()),
      const SizedBox(height: 10),
      Field(label: 'Code', controller: code, hint: '4821-7730', keyboard: TextInputType.number),
      const SizedBox(height: 10),
      More(
        children: [Field(label: 'The other device’s key (optional)', controller: fp, hint: 'AB12 CD34 …', mono: true)],
      ),
    ],
  );
}

class _AttemptView extends StatelessWidget {
  final PairAttempt a;
  final VoidCallback onBack;
  const _AttemptView(this.a, {required this.onBack});
  @override
  Widget build(BuildContext context) {
    void cancel() {
      a.set('failed', 'Canceled');
      onBack();
    }

    if (a.status == 'approved') {
      if (a.peer != null) afterBuild(() => engine.select(a.peer!.id));
      return LinkedPage(name: a.name, id: a.peer?.id);
    }
    if (a.status == 'waiting' && a.code != null) {
      return StepPage(
        bar: 'Link a device',
        step: 2,
        of: 3,
        title: 'Do both screens show this code?',
        text: 'Look at ${a.name}. The same code means nobody is in between.',
        onBack: cancel,
        alt: Btn.t('Cancel', onTap: cancel),
        children: [PairCode(a.code!), Working('Approve it on ${a.name}')],
      );
    }
    if (a.status == 'declined' || a.status == 'failed') {
      return StepPage(
        bar: 'Link a device',
        title: a.status == 'declined' ? '${a.name} said no' : 'Couldn’t link',
        text: a.error ?? 'Nothing was linked.',
        onBack: onBack,
        main: Btn.p('Try again', big: true, onTap: onBack),
        children: const [FirewallCard()],
      );
    }
    return StepPage(
      bar: 'Link a device',
      step: 1,
      of: 3,
      title: 'Connecting to ${a.name}',
      onBack: cancel,
      alt: Btn.t('Cancel', onTap: cancel),
      children: const [Working('Looking for it…')],
    );
  }
}

/// When nothing shows up nearby: this device's address and port, what usually gets in the way
/// (a firewall, a guest Wi-Fi that keeps devices apart), and the other ways to link.
class _NothingFound extends StatefulWidget {
  final void Function(String mode) onMode;
  const _NothingFound({required this.onMode});
  @override
  State<_NothingFound> createState() => _NothingFoundState();
}

class _NothingFoundState extends State<_NothingFound> {
  List<String> addrs = [];
  FirewallState fw = FirewallState.none;

  @override
  void initState() {
    super.initState();
    () async {
      final a = await engine.addresses();
      final f = await firewallState();
      if (mounted) {
        setState(() {
          addrs = a;
          fw = f;
        });
      }
    }();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final here = addrs.isEmpty ? 'no network address' : addrs.map((a) => '$a:${engine.port}').join(', ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Mut('Nothing found yet. Open FluidLink on the other device, on the same Wi-Fi.', size: 14),
          const SizedBox(height: 10),
          Tile(
            icon: Icons.lan_rounded,
            title: 'This ${engine.kind == 'computer' ? 'computer' : engine.kind}',
            sub: here,
            subLines: 2,
            trailing: addrs.isEmpty
                ? null
                : IconBtn(
                    Icons.content_copy_rounded,
                    tip: 'Copy address',
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: '${addrs.first}:${engine.port}'));
                      snack(context, 'Address copied');
                    },
                  ),
          ),
          if (engine.server.port == 0)
            Note(icon: Icons.error_outline_rounded, tint: pal.err, text: 'FluidLink couldn’t open port $kPort here, so other devices can’t reach it. ${engine.server.error ?? ''}'),
          const FirewallCard(),
          const SizedBox(height: 8),
          const Mut('Also check: both on the same Wi-Fi (not a guest network, which keeps devices apart), and on the phone FluidLink is open and allowed to use the network.', size: 13),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Btn('Type the address instead', icon: Icons.keyboard_rounded, small: true, onTap: () => widget.onMode('type')),
              Btn('Show a code', icon: Icons.qr_code_2_rounded, small: true, onTap: () => widget.onMode('show')),
            ],
          ),
        ],
      ),
    );
  }
}
