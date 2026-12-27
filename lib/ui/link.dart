import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_zxing/flutter_zxing.dart';
import 'package:qr/qr.dart';

import '../app.dart';
import '../core/discovery.dart';
import '../core/engine.dart';
import '../core/firewall.dart';
import '../core/util.dart';
import 'theme.dart';
import 'widgets.dart';

/// "Link a device": find nearby, show or scan a QR code, or type it in.
Future<void> openLink(BuildContext context) async {
  engine.discovery.search();
  await showSheet(context, (c) => const LinkSheet(), maxWidth: 560);
}

class LinkSheet extends StatefulWidget {
  const LinkSheet({super.key});
  @override
  State<LinkSheet> createState() => _LinkSheetState();
}

class _LinkSheetState extends State<LinkSheet> {
  String mode = 'nearby'; // nearby | qr | scan | type
  PairAttempt? attempt;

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

  @override
  Widget build(BuildContext context) {
    final a = attempt;
    if (a != null)
      return ListenableBuilder(
        listenable: a,
        builder: (c, _) => _AttemptView(a, onBack: () => setState(() => attempt = null)),
      );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SheetTitle('Link a device'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Pill('Find nearby', icon: Icons.wifi_find_rounded, on: mode == 'nearby', onTap: () => setState(() => mode = 'nearby')),
            Pill('Show QR code', icon: Icons.qr_code_2_rounded, on: mode == 'qr', onTap: () => setState(() => mode = 'qr')),
            Pill('Scan QR code', icon: Icons.qr_code_scanner_rounded, on: mode == 'scan', onTap: () => setState(() => mode = 'scan')),
            Pill('Type it in', icon: Icons.keyboard_rounded, on: mode == 'type', onTap: () => setState(() => mode = 'type')),
          ],
        ),
        const SizedBox(height: 14),
        switch (mode) {
          'qr' => const _ShowQr(),
          'scan' => _Scan(onLink: _fromLink),
          'type' => _TypeIn(onPair: _pair, onLink: _fromLink),
          _ => _Nearby(
            onMode: (m) => setState(() => mode = m),
            onPick: (d) => _pair(host: d.address, port: d.port, fp: d.fingerprint, name: d.name, kind: d.kind),
          ),
        },
        const SizedBox(height: 12),
        const Mut('Open FluidLink on the other device too. Both screens show the same 6-digit code; check it, then approve on the other device. Nothing goes through a server.', size: 13),
      ],
    );
  }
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
  String? link;
  List<String> addrs = [];
  Timer? _tick;

  @override
  void initState() {
    super.initState();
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
    final pal = context.pal;
    final inv = engine.invite;
    if (link == null)
      return const Center(
        child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()),
      );
    if (engine.server.port == 0) return Note(icon: Icons.error_outline_rounded, tint: pal.err, text: 'Connections are turned off: FluidLink couldn’t open port $kPort. ${engine.server.error ?? ''}');
    if (addrs.isEmpty) return Note(icon: Icons.wifi_off_rounded, tint: pal.warn, text: 'No network address to show. Connect to Wi-Fi or a VPN first.');
    final left = inv == null ? 0 : inv.until.difference(DateTime.now()).inMinutes + 1;
    Widget copyRow(String label, String value) => Tile(
      title: label,
      sub: value,
      trailing: IconBtn(
        Icons.content_copy_rounded,
        tip: 'Copy $label',
        onTap: () {
          Clipboard.setData(ClipboardData(text: value));
          snack(context, '$label copied');
        },
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
            child: SizedBox.square(dimension: 220, child: QrView(link!)),
          ),
        ),
        const SizedBox(height: 10),
        Mut('Scan this with FluidLink on the other device. Works once, for $left more min.', align: TextAlign.center),
        const SizedBox(height: 8),
        Box(
          padding: const EdgeInsets.all(4),
          child: Column(
            children: [
              copyRow('Address', '${addrs.first}:${engine.port}'),
              if (addrs.length > 1) copyRow('Other addresses', addrs.skip(1).map((a) => '$a:${engine.port}').join(', ')),
              copyRow('Pairing code', inv?.code ?? ''),
              copyRow('Fingerprint', groupFp(engine.me.fingerprint)),
            ],
          ),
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
          const Mut('This computer has no camera to scan with. On the other device, open Link a device › Show QR code and scan it from there, or paste its link here.', size: 14),
        const SizedBox(height: 12),
        Field(label: 'Or paste a FluidLink link', controller: paste, hint: 'fluidlink://pair?…', mono: true),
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
  const _TypeIn({required this.onPair, required this.onLink});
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
      Field(label: 'Pairing code (if it shows one)', controller: code, hint: '1234-5678', keyboard: TextInputType.number),
      const SizedBox(height: 10),
      Field(label: 'Fingerprint (optional, any spacing)', controller: fp, hint: 'AB12 CD34 …', mono: true),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerRight,
        child: Btn.p('Link', icon: Icons.link_rounded, onTap: _go),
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
    final pal = context.pal;
    final big = TextStyle(fontSize: 46, fontWeight: FontWeight.w600, letterSpacing: 2, color: pal.ink, fontFeatures: const [FontFeature.tabularFigures()]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetTitle(switch (a.status) {
          'approved' => 'Linked with ${a.name}',
          'declined' => '${a.name} said no',
          'failed' => 'Couldn’t link',
          _ => 'Check the code',
        }),
        if (a.status == 'connecting')
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
        if (a.status == 'waiting' && a.code != null) ...[
          Mut('Make sure ${a.name} shows the same code, then approve it there.', size: 15),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(a.code!, textAlign: TextAlign.center, style: big),
          ),
          const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))),
          const SizedBox(height: 10),
          Btn.t(
            'Cancel',
            onTap: () {
              a.set('failed', 'Canceled');
              onBack();
            },
          ),
        ],
        if (a.status == 'approved') ...[
          Mut('${a.name} is linked. Choose what it can use in FluidLink on the phone.', size: 15),
          const SizedBox(height: 16),
          Btn.p(
            'Done',
            big: true,
            onTap: () {
              if (a.peer != null) engine.select(a.peer!.id);
              Navigator.of(context).pop();
            },
          ),
        ],
        if (a.status == 'declined' || a.status == 'failed') ...[Mut(a.error ?? 'Nothing was linked.', size: 15), const SizedBox(height: 16), Btn('Try again', onTap: onBack)],
      ],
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
          if (fw.blocking) ...[
            Note(
              icon: Icons.shield_rounded,
              tint: pal.warn,
              text: fw.sure
                  ? 'This computer’s firewall (${fw.name}) blocks FluidLink’s port $kPort, so other devices can’t find or reach it. Open it with:'
                  : 'This computer’s firewall (${fw.name}) is on and may block FluidLink’s port $kPort. If nothing shows up, open it with:',
            ),
            const SizedBox(height: 6),
            Box(
              color: pal.s2,
              radius: 12,
              padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
              child: Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      fw.fix!,
                      style: TextStyle(fontFamily: 'monospace', fontSize: 13, color: pal.ink),
                    ),
                  ),
                  IconBtn(
                    Icons.content_copy_rounded,
                    tip: 'Copy command',
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: fw.fix!));
                      snack(context, 'Command copied. Run it in a terminal, then Look again.');
                    },
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          const Mut('Also check: both on the same Wi-Fi (not a guest network, which keeps devices apart), and on the phone FluidLink is open and allowed to use the network.', size: 13),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Btn('Type the address instead', icon: Icons.keyboard_rounded, small: true, onTap: () => widget.onMode('type')),
              Btn('Show QR code', icon: Icons.qr_code_2_rounded, small: true, onTap: () => widget.onMode('qr')),
            ],
          ),
        ],
      ),
    );
  }
}
