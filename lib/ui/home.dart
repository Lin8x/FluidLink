import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../core/engine.dart';
import '../core/host.dart';
import '../core/native.dart';
import '../core/util.dart';
import 'away.dart';
import 'devices.dart';
import 'layout.dart';
import 'link.dart';
import 'shell.dart';
import 'security.dart';
import 'theme.dart';
import 'tools.dart';
import 'widgets.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String filter = 'all';
  String q = '';
  bool all = false;

  @override
  Widget build(BuildContext context) => Watch(
    builder: (context) {
      final devs = engine.linked;
      if (devs.isEmpty) return const _Welcome();
      final c = engine.selected!;
      return ListView(
        key: const PageStorageKey('home'),
        padding: pagePad(context),
        children: [
          Readable(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (Platform.isAndroid) ...[const ThisPhoneCard(), const SizedBox(height: 12)],
                _Hero(conn: c),
                Sec(
                  'Your devices',
                  trailing: Btn.t('Link a device', icon: Icons.add_rounded, small: true, onTap: () => openLink(context)),
                ),
                _deviceList(context, devs),
                const _Next(),
                if (c.peer.phoneLike) ...[Sec('What you can do with ${c.peer.name}'), _Features(conn: c)],
              ],
            ),
          ),
        ],
      );
    },
  );

  Widget _deviceList(BuildContext context, List<PeerConn> devs) {
    final on = devs.where((d) => d.online).length;
    var list = devs;
    if (filter == 'on') list = list.where((d) => d.online).toList();
    if (filter == 'off') list = list.where((d) => !d.online).toList();
    if (q.isNotEmpty) list = list.where((d) => '${d.peer.name} ${d.peer.os} ${d.link}'.toLowerCase().contains(q.toLowerCase())).toList();
    final big = devs.length > 6;
    final cap = big && !all ? 6 : list.length;
    final cols = switch (context.shape) {
      WindowShape.veryWide => 4,
      WindowShape.wide => 3,
      WindowShape.medium || WindowShape.shortWide => 2,
      _ => 1,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SameDevice(),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Pill('${countText(devs.length)} devices', on: filter == 'all', onTap: () => setState(() => filter = 'all')),
            Pill('${countText(on)} online', lead: const Dot(), on: filter == 'on', onTap: () => setState(() => filter = 'on')),
            Pill('${countText(devs.length - on)} offline', lead: const Dot(on: false), on: filter == 'off', onTap: () => setState(() => filter = 'off')),
            if (big) SearchField(hint: 'Search devices', maxWidth: 280, onChanged: (v) => setState(() => q = v)),
          ],
        ),
        const SizedBox(height: 10),
        if (list.isEmpty)
          Empty(
            icon: Icons.search_off_rounded,
            title: 'No devices match',
            actions: [
              Btn(
                'Clear filters',
                onTap: () => setState(() {
                  filter = 'all';
                  q = '';
                }),
              ),
            ],
          )
        else
          LayoutBuilder(
            builder: (context, box) {
              final w = (box.maxWidth - (cols - 1) * 10) / cols;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final d in list.take(cap))
                    SizedBox(
                      width: w,
                      child: _DeviceCard(conn: d),
                    ),
                ],
              );
            },
          ),
        if (big)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              children: [
                Mut('Showing ${countText(cap.clamp(0, list.length))} of ${countText(list.length)}'),
                if (list.length > cap) Btn.t('Show all ${countText(list.length)}', small: true, onTap: () => setState(() => all = true)),
              ],
            ),
          ),
      ],
    );
  }
}

/// What's worth doing next: a PIN, or a way to connect when out.
class _Next extends StatelessWidget {
  const _Next();
  @override
  Widget build(BuildContext context) => Watch(
    also: engine.lock,
    builder: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!engine.lock.isSet)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Note(
              icon: Icons.lock_rounded,
              text: 'Choose a PIN to keep your texts and photos private if someone else picks this ${engine.kind} up.',
              action: Btn('Choose a PIN', small: true, onTap: () => choosePin(context)),
            ),
          ),
        if (!awayReady)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Box(
              padding: const EdgeInsets.all(4),
              child: Tile(icon: Icons.travel_explore_rounded, title: 'Connect away from home', sub: awayText(), trailing: const Icon(Icons.chevron_right_rounded), onTap: () => openAway(context)),
            ),
          ),
      ],
    ),
  );
}

class _Welcome extends StatelessWidget {
  const _Welcome();
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final feats = [
      (Icons.wifi_find_rounded, 'Find nearby', 'Install FluidLink on the phone. It appears here by itself; both screens show the same 6-digit code.'),
      (Icons.qr_code_2_rounded, 'Scan a QR code', 'For a phone on another network, or a VPN like Tailscale.'),
      (Icons.keyboard_rounded, 'Type it in', 'Any address and port, a pairing code and an optional fingerprint.'),
      (Icons.lock_rounded, 'Private by design', 'No account and no cloud. Devices talk directly over encrypted connections.'),
    ];
    return ListView(
      padding: pagePad(context),
      children: [
        Readable(
          max: 760,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Box(
                padding: const EdgeInsets.all(22),
                gradient: LinearGradient(colors: [mix(pal.p, pal.s1, .3), pal.s1], begin: Alignment.topLeft, end: Alignment.bottomRight),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (context.shape.decorations) ...[const Logo(size: 56), const SizedBox(height: 14)],
                    Text(
                      isPhone ? 'Your phone, on your computer' : 'Your phone, on your computer',
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600, color: pal.ink, height: 1.15),
                    ),
                    const SizedBox(height: 8),
                    Mut(
                      isPhone
                          ? 'Open FluidLink on your computer and link this phone. Then see its screen there, open its apps in windows, grab photos and files, and answer texts without picking it up.'
                          : 'See and control its screen, open its apps in their own windows, grab photos and files, and answer texts, all without picking it up. Works with Android phones and tablets, and other computers.',
                      size: 15,
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Btn.p('Link a device', icon: Icons.add_link_rounded, onTap: () => openLink(context)),
                        if (isPhone) Btn('Set up this phone', icon: Icons.tune_rounded, onTap: () => openPhoneSetup(context)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (c, box) {
                  final cols = box.maxWidth > 640 ? 2 : 1;
                  final w = (box.maxWidth - (cols - 1) * 10) / cols;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final f in feats)
                        SizedBox(
                          width: w,
                          child: Box(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(f.$1, color: pal.p2),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        f.$2,
                                        style: TextStyle(fontWeight: FontWeight.w600, color: pal.ink),
                                      ),
                                      Mut(f.$3),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              if (Platform.isAndroid) ...[const SizedBox(height: 14), const ThisPhoneCard()],
            ],
          ),
        ),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  final PeerConn conn;
  const _Hero({required this.conn});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final c = conn;
    final phone = c.peer.phoneLike;
    final stats = <(IconData, String)>[
      if (c.online) ...[
        if (c.battery != null) (c.charging ? Icons.battery_charging_full_rounded : Icons.battery_5_bar_rounded, '${c.battery}%${c.charging ? ' charging' : ''}'),
        (
          c.link == 'USB cable'
              ? Icons.usb_rounded
              : c.link == 'VPN'
              ? Icons.vpn_lock_rounded
              : Icons.wifi_rounded,
          '${c.link}${c.latencyMs != null ? ' · ${c.latencyMs} ms' : ''}',
        ),
        if (c.free > 0) (Icons.storage_rounded, '${sizeText(c.free)} free'),
      ] else
        (Icons.cloud_off_rounded, c.connecting ? 'Connecting…' : 'Offline${c.peer.lastSeen != null ? ' · last seen ${agoText(c.peer.lastSeen!)}' : ''}'),
    ];
    final actions = <Widget>[
      if (c.online) ...[
        if (phone)
          Btn.p('Mirror screen', icon: Icons.cast_rounded, small: true, onTap: () => shell.go(Place.screen))
        else if (Platform.isAndroid)
          Btn.p('Share my screen', icon: Icons.cast_rounded, small: true, onTap: () => shell.go(Place.screen)),
        if (c.can('photos')) Btn('Photos', icon: Icons.photo_library_rounded, small: true, onTap: () => shell.go(Place.photos)),
        if (c.can('files')) Btn('Files', icon: Icons.folder_rounded, small: true, onTap: () => shell.go(Place.files)),
        if (c.can('messages')) Btn('Messages', icon: Icons.chat_rounded, small: true, onTap: () => shell.go(Place.messages)),
        if (c.can('clipboard')) Btn('Send clipboard', icon: Icons.content_paste_go_rounded, small: true, onTap: () => sendClipboardTo(context, c)),
        if (c.can('tools')) Btn('Ring', icon: Icons.ring_volume_rounded, small: true, onTap: () => ringDevice(context, c)),
      ] else ...[
        Btn.p('Reconnect', icon: Icons.refresh_rounded, small: true, onTap: c.poke),
        Btn('Test connection', icon: Icons.network_check_rounded, small: true, onTap: () => openTest(context, c)),
      ],
    ];
    final art = Container(
      width: phone ? 92 : 132,
      height: phone ? 150 : 96,
      decoration: BoxDecoration(color: pal.s2, borderRadius: BorderRadius.circular(phone ? 20 : 14)),
      child: Icon(deviceIcon(c.peer.kind, c.peer.os), size: 44, color: pal.p2),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          c.peer.name,
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: pal.ink),
        ),
        Mut('${c.peer.os}${c.model.isNotEmpty ? ' · ${c.model}' : ''}'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            for (final s in stats)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(s.$1, size: 18, color: pal.mut),
                  const SizedBox(width: 5),
                  Mut(s.$2, size: 14),
                ],
              ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: actions),
      ],
    );
    return Box(
      padding: const EdgeInsets.all(18),
      child: context.shape.decorations && context.shape != WindowShape.narrowTall
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                art,
                const SizedBox(width: 18),
                Expanded(child: text),
              ],
            )
          : text,
    );
  }
}

class _DeviceCard extends StatelessWidget {
  final PeerConn conn;
  const _DeviceCard({required this.conn});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final c = conn;
    final sel = engine.selected?.peer.id == c.peer.id;
    return Material(
      color: sel ? pal.pc : pal.s1,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => engine.select(c.peer.id),
        onLongPress: () => deviceMenu(context, c),
        onSecondaryTap: () => deviceMenu(context, c),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(deviceIcon(c.peer.kind, c.peer.os), color: pal.ink),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.peer.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w600, color: pal.ink),
                        ),
                        Mut(c.peer.os, lines: 1),
                      ],
                    ),
                  ),
                  Dot(on: c.online),
                  IconBtn(Icons.more_vert_rounded, tip: 'Rename, test or unlink', onTap: () => deviceMenu(context, c)),
                ],
              ),
              const SizedBox(height: 8),
              Mut(
                c.online
                    ? [c.link, if (c.battery != null) '${c.battery}%', if (c.latencyMs != null) '${c.latencyMs} ms'].join(' · ')
                    : (c.connecting ? 'Connecting…' : 'Offline${c.peer.lastSeen != null ? ' · ${agoText(c.peer.lastSeen!)}' : ''}'),
                lines: 1,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void deviceMenu(BuildContext context, PeerConn c) {
  showSheet(
    context,
    (s) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetTitle(c.peer.name),
        Tile(
          icon: Icons.edit_rounded,
          title: 'Rename',
          onTap: () async {
            Navigator.of(s).pop();
            final n = await askText(context, 'Rename ${c.peer.name}', initial: c.peer.name);
            if (n != null) await engine.rename(c.peer, n);
          },
        ),
        Tile(
          icon: Icons.network_check_rounded,
          title: 'Test connection',
          onTap: () {
            Navigator.of(s).pop();
            openTest(context, c);
          },
        ),
        Tile(
          icon: Icons.link_off_rounded,
          title: 'Unlink',
          sub: 'It stops having access right away',
          onTap: () async {
            Navigator.of(s).pop();
            await cutOff(context, c.peer);
          },
        ),
      ],
    ),
  );
}

class _Features extends StatelessWidget {
  final PeerConn conn;
  const _Features({required this.conn});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final tb = Platform.isWindows
        ? 'taskbar'
        : Platform.isMacOS
        ? 'Dock'
        : 'panel';
    final feats = [
      (Icons.cast_rounded, 'Mirror and control', 'Click, type and scroll on the phone from here.', Place.screen),
      (Icons.open_in_new_rounded, 'Phone apps as windows', 'Open an app in its own window. Pin it to your $tb.', Place.apps),
      (Icons.photo_library_rounded, 'Photos, instantly', 'New photos show up here seconds after you take them.', Place.photos),
      (Icons.edit_rounded, 'Edit in your editor', 'Open in any editor; the edit goes back to the phone as a new version.', Place.photos),
      (Icons.folder_open_rounded, 'Files like a drive', 'Browse, edit, drag and drop both ways.', Place.files),
      (Icons.chat_rounded, 'Texts', 'Read and answer texts here, or hand off to FluidMessages.', Place.messages),
      (Icons.content_paste_rounded, 'Shared clipboard', 'Copy on one, paste on the other.', Place.tools),
      (Icons.notifications_rounded, 'Notifications', 'See them here and reply without picking up the phone.', Place.tools),
    ];
    return LayoutBuilder(
      builder: (c, box) {
        final cols = (box.maxWidth / 260).floor().clamp(1, 4);
        final w = (box.maxWidth - (cols - 1) * 10) / cols;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final f in feats)
              SizedBox(
                width: w,
                child: Box(
                  onTap: () => shell.go(f.$4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(f.$1, color: pal.p2),
                      const SizedBox(height: 8),
                      Text(
                        f.$2,
                        style: TextStyle(fontWeight: FontWeight.w600, color: pal.ink),
                      ),
                      Mut(f.$3),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// On the phone: what each linked computer may use here, and the system permissions behind it.
class ThisPhoneCard extends StatefulWidget {
  const ThisPhoneCard({super.key});
  @override
  State<ThisPhoneCard> createState() => _ThisPhoneCardState();
}

class _ThisPhoneCardState extends State<ThisPhoneCard> with WidgetsBindingObserver {
  Map perms = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from Android's settings, where something may have been switched on or off.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final m = await Native.map('permissions').catchError((_) => {});
    if (mounted) setState(() => perms = m);
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final computers = engine.linked;
    final missing = [if (perms['files'] == false) 'files', if (perms['notifications'] == false) 'notifications', if (perms['sms'] == false) 'texts'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in computers)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Box(
              gradient: LinearGradient(colors: [mix(pal.p, pal.s1, .3), pal.s1], begin: Alignment.topLeft, end: Alignment.bottomRight),
              child: Row(
                children: [
                  Icon(deviceIcon(c.peer.kind, c.peer.os), color: pal.ink),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.peer.name,
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17, color: pal.ink),
                        ),
                        Mut(c.online ? 'Connected · ${c.link}${c.latencyMs != null ? ' · ${c.latencyMs} ms' : ''}' : 'Out of range · reconnects by itself'),
                      ],
                    ),
                  ),
                  Dot(on: c.online),
                ],
              ),
            ),
          ),
        if (missing.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Note(
              icon: Icons.lock_open_rounded,
              tint: pal.warn,
              text: 'Android hasn’t allowed ${missing.join(', ')} yet, so your computer can’t see them.',
              action: Btn(
                'Allow',
                small: true,
                onTap: () async {
                  await openPhoneSetup(context);
                  await _load();
                },
              ),
            ),
          ),
        if (perms['post'] == false && computers.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Note(
              icon: Icons.notifications_off_rounded,
              tint: pal.warn,
              text: 'Notifications from FluidLink are off, so you can’t stop the ringing here when a computer rings this phone.',
              action: Btn('Turn on', small: true, onTap: () => Native.call('askPermission', {'which': 'post'}).then((_) => _load())),
            ),
          ),
        if (computers.isNotEmpty) ...[Sec('What your computers can use'), for (final c in computers) PermsCard(conn: c)],
      ],
    );
  }
}

class PermsCard extends StatelessWidget {
  final PeerConn conn;
  const PermsCard({super.key, required this.conn});
  @override
  Widget build(BuildContext context) {
    final p = conn.peer.perms;
    Widget sw(String cap, IconData icon, String title, String sub) => SwitchTile(
      icon: icon,
      title: title,
      sub: sub,
      value: p.allows(cap),
      onChanged: (v) {
        p.set(cap, v);
        engine.savePerms();
      },
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Box(
        padding: const EdgeInsets.all(4),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      conn.peer.name,
                      style: TextStyle(fontWeight: FontWeight.w700, color: context.pal.mut),
                    ),
                  ),
                ],
              ),
            ),
            sw('photos', Icons.photo_library_rounded, 'Photos', 'Browse, save, edit and delete with undo'),
            sw('files', Icons.folder_rounded, 'Files', 'Your storage, like a drive'),
            sw('notifications', Icons.notifications_rounded, 'Notifications', 'See and reply'),
            sw('messages', Icons.chat_rounded, 'Texts', 'Read and send SMS'),
            sw('clipboard', Icons.content_paste_rounded, 'Clipboard', 'Shared both ways'),
            sw('tools', Icons.widgets_rounded, 'Ring, links and media', 'Find my phone, open links, play and pause'),
            Tile(
              icon: Icons.cast_rounded,
              title: 'Screen',
              sub: !p.screen ? 'Off. Nothing is shown' : 'Asks you every time',
              subLines: 2,
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () {
                engine.select(conn.peer.id);
                navKey.currentState?.popUntil((r) => r.isFirst);
                shell.go(Place.screen);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// The Android permissions FluidLink needs, each asked only when its switch is tapped.
Future<void> openPhoneSetup(BuildContext context) => showSheet(context, (c) => const _PhoneSetup());

class _PhoneSetup extends StatefulWidget {
  const _PhoneSetup();
  @override
  State<_PhoneSetup> createState() => _PhoneSetupState();
}

class _PhoneSetupState extends State<_PhoneSetup> with WidgetsBindingObserver {
  Map perms = {};
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final m = await Native.map('permissions').catchError((_) => {});
    if (mounted) setState(() => perms = m);
  }

  @override
  Widget build(BuildContext context) {
    Widget row(String key, IconData icon, String title, String sub, String ask) => Tile(
      icon: icon,
      title: title,
      sub: sub,
      subLines: 3,
      trailing: perms[key] == true
          ? Icon(Icons.check_circle_rounded, color: context.pal.ok)
          : Btn('Allow', small: true, onTap: () => Native.call('askPermission', {'which': ask}).then((_) => _load())),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SheetTitle('Set up this phone'),
        const Mut('Each one is only used for what it says. Your linked computers only get what you also allow per computer.', size: 14),
        const SizedBox(height: 8),
        row('files', Icons.folder_rounded, 'Files and photos', 'Lets your computer browse your storage and photos', 'files'),
        row('notifications', Icons.notifications_rounded, 'Notifications', 'Shows them on your computer and lets you reply', 'notifications'),
        row('sms', Icons.chat_rounded, 'Texts', 'Read and send SMS from your computer', 'sms'),
        row('post', Icons.notifications_active_rounded, 'Notifications from FluidLink', 'Shows that it is connected, and lets you stop the phone when a computer rings it', 'post'),
        row('battery', Icons.battery_saver_rounded, 'Run in the background', 'So your computer can reach the phone with the screen off', 'battery'),
        const SizedBox(height: 12),
        Btn.p('Done', onTap: () => Navigator.of(context).pop()),
      ],
    );
  }
}

String freeText(int b) => b < 0 ? '' : '${sizeText(b)} free';
Future<int> rootFree() => freeSpace(engine.host.root);
