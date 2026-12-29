import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app.dart';
import '../core/discovery.dart';
import '../core/clip.dart';
import '../core/desktop_entry.dart';
import '../core/editors.dart';
import '../core/engine.dart';
import '../core/pgp.dart';
import '../core/updates.dart';
import '../core/util.dart';
import '../mirror/adb.dart';
import 'firewall_card.dart';
import 'home.dart';
import 'layout.dart';
import 'link.dart';
import 'screen.dart';
import 'theme.dart';
import 'tools.dart';
import 'widgets.dart';

/// Settings, grouped and searchable, like the mockup.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _Group {
  final String id, title;
  final IconData icon;
  final List<String> words;
  const _Group(this.id, this.title, this.icon, this.words);
}

const _groups = [
  _Group('device', 'This device', Icons.badge_rounded, ['name', 'linking', 'discover', 'qr', 'nearby']),
  _Group('linked', 'Linked devices', Icons.devices_rounded, ['unlink', 'rename', 'test', 'connection', 'permissions']),
  _Group('sharing', 'Sharing', Icons.share_rounded, ['clipboard', 'notifications', 'permissions']),
  _Group('screen', 'Screen', Icons.cast_rounded, ['quality', 'adb', 'wireless', 'debugging', 'awake', 'screen off']),
  _Group('photos', 'Photos and files', Icons.photo_library_rounded, ['editor', 'save', 'folder', 'edits']),
  _Group('look', 'Look', Icons.palette_rounded, ['theme', 'dark', 'light', 'black', 'text', 'motion', 'colour', 'color']),
  _Group('about', 'About and updates', Icons.info_rounded, ['version', 'update', 'beta', 'verify', 'key', 'fingerprint', 'diagnostics', 'license']),
];

class _SettingsPageState extends State<SettingsPage> {
  String open = 'device';
  String q = '';
  bool picked = false; // on one-pane windows: a group is open
  final _search = TextEditingController();
  final _listKey = GlobalKey(), _pageKey = GlobalKey();

  List<_Group> get shown => q.isEmpty ? _groups : _groups.where((g) => '${g.title} ${g.words.join(' ')}'.toLowerCase().contains(q.toLowerCase())).toList();

  @override
  Widget build(BuildContext context) => Watch(
    also: updates,
    builder: (context) {
      final pal = context.pal;
      final two = context.shape.twoPane;
      final list = KeyedSubtree(
        key: _listKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: SearchField(hint: 'Search settings', maxWidth: 600, controller: _search, onChanged: (v) => setState(() => q = v)),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  for (final g in shown)
                    Tile(
                      icon: g.icon,
                      title: g.title,
                      selected: two && open == g.id,
                      onTap: () => setState(() {
                        open = g.id;
                        picked = true;
                      }),
                      trailing: two ? null : const Icon(Icons.chevron_right_rounded),
                    ),
                  if (shown.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Mut('No settings match')),
                ],
              ),
            ),
          ],
        ),
      );
      final page = KeyedSubtree(
        key: _pageKey,
        child: ListView(
          key: PageStorageKey('settings-$open'),
          padding: pagePad(context),
          children: [
            if (!two)
              Align(
                alignment: Alignment.centerLeft,
                child: Btn.t('All settings', icon: Icons.arrow_back_rounded, small: true, onTap: () => setState(() => picked = false)),
              ),
            Readable(max: 760, child: _body(context, open)),
          ],
        ),
      );
      if (two) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 280, child: list),
            VerticalDivider(width: 1, color: pal.line),
            Expanded(child: page),
          ],
        );
      }
      return picked ? page : list;
    },
  );

  Widget _card(List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Box(
      padding: const EdgeInsets.all(4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    ),
  );

  Widget _body(BuildContext context, String id) {
    final s = engine.settings;
    final pal = context.pal;
    switch (id) {
      case 'device':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _card([
              Tile(
                icon: Icons.badge_rounded,
                title: 'Name',
                sub: s.deviceName,
                trailing: const Icon(Icons.edit_rounded),
                onTap: () async {
                  final n = await askText(context, 'Name this device', initial: s.deviceName);
                  if (n != null && n.trim().isNotEmpty) {
                    s.deviceName = n.trim();
                    await engine.save();
                  }
                },
              ),
              SwitchTile(
                icon: Icons.wifi_find_rounded,
                title: 'Others can find and link this device',
                sub: 'Nearby devices see it on this network (UDP and TCP port $kPort). A QR code or typed one-time code still works when this is off.',
                value: s.discoverable,
                onChanged: engine.setDiscoverable,
              ),
              Tile(icon: Icons.qr_code_2_rounded, title: 'Link a device', sub: 'Find nearby, show or scan a QR code, or type it in', onTap: () => openLink(context)),
              if (isDesktop) const Padding(padding: EdgeInsets.fromLTRB(12, 8, 12, 8), child: FirewallCard(always: true)),
              if (DesktopEntry.applies)
                SwitchTile(
                  icon: Icons.apps_rounded,
                  title: 'Show FluidLink in the app menu',
                  sub: 'With its icon, so the taskbar shows it too. Points at this AppImage.',
                  value: s.appMenu,
                  onChanged: (v) async {
                    s.appMenu = v;
                    await engine.save();
                    await DesktopEntry.sync(wanted: v);
                  },
                ),
            ]),
            if (Platform.isAndroid)
              _card([Tile(icon: Icons.tune_rounded, title: 'Set up this phone', sub: 'Android permissions for files, notifications and texts', onTap: () => openPhoneSetup(context))]),
            Mut('Firewall: FluidLink uses TCP and UDP port $kPort on your local network. Over the internet, use a VPN like Tailscale, ZeroTier or WireGuard and link by address.'),
          ],
        );
      case 'linked':
        final devs = engine.linked;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (devs.isEmpty)
              Empty(
                icon: Icons.devices_rounded,
                title: 'Nothing linked yet',
                actions: [Btn.p('Link a device', onTap: () => openLink(context))],
              ),
            for (final c in devs)
              _card([
                Tile(
                  icon: deviceIcon(c.peer.kind, c.peer.os),
                  title: c.peer.name,
                  sub: '${c.peer.os} · ${c.online ? 'online · ${c.link}' : 'offline'}${c.peer.lastSeen != null ? ' · seen ${agoText(c.peer.lastSeen!)}' : ''}',
                  trailing: Dot(on: c.online),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    const SizedBox(width: 6),
                    Btn(
                      'Rename',
                      small: true,
                      onTap: () async {
                        final n = await askText(context, 'Rename ${c.peer.name}', initial: c.peer.name);
                        if (n != null) await engine.rename(c.peer, n);
                      },
                    ),
                    Btn('Test connection', small: true, onTap: () => testConnection(context, c)),
                    Btn(
                      'Unlink',
                      small: true,
                      kind: BtnKind.danger,
                      onTap: () async {
                        if (await confirm(context, 'Unlink ${c.peer.name}?', 'It loses access right away, on both sides.', yes: 'Unlink', danger: true)) await engine.unlink(c.peer);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 4), child: Mut('What ${c.peer.name} can use on this device:')),
                PermsCard(conn: c),
              ]),
            if (devs.length > 1)
              Btn(
                'Unlink all',
                kind: BtnKind.danger,
                onTap: () async {
                  if (!await confirm(context, 'Unlink every device?', 'They all lose access right away.', yes: 'Unlink all', danger: true)) return;
                  for (final c in engine.linked) {
                    await engine.unlink(c.peer);
                  }
                },
              ),
          ],
        );
      case 'sharing':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _card([
              SwitchTile(
                icon: Icons.content_paste_rounded,
                title: 'Sync clipboard',
                sub: 'Copies go automatically to the devices set to get them below. “Send clipboard to …” works either way. Copies a password manager marks private are never sent.',
                value: s.shareClipboard,
                onChanged: (v) {
                  s.shareClipboard = v;
                  engine.save();
                },
              ),
              Tile(
                icon: Icons.timer_outlined,
                title: 'Synced copies stay on the clipboard',
                sub: 'Afterwards they’re cleared, unless you copied something else',
                trailing: PopupMenuButton<int>(
                  initialValue: s.clipExpire,
                  onSelected: (v) {
                    s.clipExpire = v;
                    engine.save();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 120, child: Text('2 minutes')),
                    PopupMenuItem(value: 600, child: Text('10 minutes')),
                    PopupMenuItem(value: 3600, child: Text('1 hour')),
                    PopupMenuItem(value: 0, child: Text('Until replaced')),
                  ],
                  child: Padding(padding: const EdgeInsets.all(8), child: Text({120: '2 minutes', 600: '10 minutes', 3600: '1 hour', 0: 'Until replaced'}[s.clipExpire] ?? '${s.clipExpire} s')),
                ),
              ),
              SwitchTile(
                icon: Icons.history_rounded,
                title: 'Keep recent items',
                sub: 'The last few copies, sent and received, in Tools › Clipboard. Kept only until FluidLink closes.',
                value: s.clipHistory,
                onChanged: (v) {
                  s.clipHistory = v;
                  if (!v) engine.clipHistory.clear();
                  engine.save();
                },
              ),
            ]),
            if (engine.linked.isNotEmpty) ...[
              Padding(padding: const EdgeInsets.fromLTRB(4, 6, 4, 8), child: Mut('Clipboard with each device')),
              _card([
                for (final c in engine.linked)
                  Tile(
                    icon: deviceIcon(c.peer.kind, c.peer.os),
                    title: c.peer.name,
                    sub: engine.clipModeOf(c.peer).hint,
                    trailing: PopupMenuButton<ClipMode>(
                      initialValue: engine.clipModeOf(c.peer),
                      onSelected: (m) => engine.setClipMode(c.peer, m),
                      itemBuilder: (_) => [for (final m in ClipMode.values) PopupMenuItem(value: m, child: Text(m.label))],
                      child: Padding(padding: const EdgeInsets.all(8), child: Text(engine.clipModeOf(c.peer).label)),
                    ),
                  ),
              ]),
            ],
            _card([
              SwitchTile(
                icon: Icons.notifications_rounded,
                title: 'Send this device’s notifications',
                sub: 'Linked computers show them and can reply. Choose per computer in Linked devices.',
                value: s.mirrorNotifications,
                onChanged: (v) {
                  s.mirrorNotifications = v;
                  engine.save();
                },
              ),
            ]),
          ],
        );
      case 'screen':
        return Watch(
          also: mirrors,
          builder: (context) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _card([
                Tile(
                  icon: Icons.high_quality_rounded,
                  title: 'Quality',
                  sub: {'auto': 'Auto (1080p, 60 fps)', 'sharp': 'Sharpest (1440p)', 'smooth': 'Smoothest (720p, 60 fps)', 'saver': 'Data saver (540p, 30 fps)'}[s.quality],
                  trailing: PopupMenuButton<String>(
                    initialValue: s.quality,
                    onSelected: (v) {
                      s.quality = v;
                      engine.save();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'auto', child: Text('Auto')),
                      PopupMenuItem(value: 'sharp', child: Text('Sharpest')),
                      PopupMenuItem(value: 'smooth', child: Text('Smoothest')),
                      PopupMenuItem(value: 'saver', child: Text('Data saver')),
                    ],
                  ),
                ),
                SwitchTile(
                  icon: Icons.coffee_rounded,
                  title: 'Keep the phone awake while shown',
                  value: s.keepAwake,
                  onChanged: (v) {
                    s.keepAwake = v;
                    engine.save();
                  },
                ),
                SwitchTile(
                  icon: Icons.mobile_off_rounded,
                  title: 'Turn the phone’s screen off while shown',
                  sub: 'Saves its battery; you still see and use it here',
                  value: s.screenOffWhileMirroring,
                  onChanged: (v) {
                    s.screenOffWhileMirroring = v;
                    engine.save();
                  },
                ),
              ]),
              _card([
                FutureBuilder<String?>(
                  future: Adb.find(),
                  builder: (c, snap) => Tile(
                    icon: Icons.terminal_rounded,
                    title: 'Android platform tools (adb)',
                    sub: snap.data ?? 'Not installed',
                    subLines: 2,
                    trailing: snap.data == null ? Btn('Download', small: true, onTap: mirrors.downloading ? null : mirrors.downloadTools) : null,
                  ),
                ),
                if (mirrors.downloading)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: LinearProgressIndicator(value: mirrors.progress == 0 ? null : mirrors.progress),
                  ),
                Tile(
                  icon: Icons.phone_android_rounded,
                  title: 'Connected over adb',
                  sub: mirrors.devices.isEmpty ? 'None right now' : mirrors.devices.map((d) => '${d.model.isEmpty ? d.serial : d.model} (${d.wireless ? 'Wi-Fi' : 'USB'}, ${d.state})').join(', '),
                  subLines: 3,
                  trailing: IconBtn(Icons.refresh_rounded, tip: 'Look again', onTap: mirrors.refresh),
                ),
              ]),
              const Mut('Screen sharing uses scrcpy’s server (Apache-2.0) over Android’s debugging bridge. Nothing leaves your network.'),
            ],
          ),
        );
      case 'photos':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _card([
              FutureBuilder<List<Editor>>(
                future: Editors.installed(),
                builder: (c, snap) {
                  final list = snap.data ?? const [Editors.system];
                  final name = s.editor == 'ask' ? 'Ask each time' : list.where((e) => e.id == s.editor).map((e) => e.name).firstOrNull ?? s.editor;
                  return Tile(
                    icon: Icons.brush_rounded,
                    title: 'Edit photos in',
                    sub: name,
                    trailing: PopupMenuButton<String>(
                      initialValue: s.editor,
                      onSelected: (v) {
                        s.editor = v;
                        engine.save();
                      },
                      itemBuilder: (_) => [const PopupMenuItem(value: 'ask', child: Text('Ask each time')), for (final e in list) PopupMenuItem(value: e.id, child: Text(e.name))],
                    ),
                  );
                },
              ),
              SwitchTile(
                icon: Icons.copy_all_rounded,
                title: 'Save edits as a new version',
                sub: 'Keeps the original on the phone and adds “(edited)”',
                value: s.editsAsCopy,
                onChanged: (v) {
                  s.editsAsCopy = v;
                  engine.save();
                },
              ),
              if (isDesktop)
                Tile(
                  icon: Icons.folder_rounded,
                  title: 'Save to computer puts things in',
                  sub: engine.saveFolder,
                  subLines: 2,
                  trailing: const Icon(Icons.edit_rounded),
                  onTap: () async {
                    final d = await FilePicker.getDirectoryPath();
                    if (d != null) {
                      s.saveFolder = d;
                      await engine.save();
                    }
                  },
                ),
            ]),
          ],
        );
      case 'look':
        final t = s.theme;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _card([
              Padding(
                padding: const EdgeInsets.all(12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (v, l) in [('black', 'Black'), ('dark', 'Dark'), ('light', 'Light'), ('system', 'Match system')])
                      Pill(
                        l,
                        on: t.wall == v,
                        onTap: () {
                          t.wall = v;
                          engine.save();
                        },
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final e in presets.entries)
                      Tooltip(
                        message: e.value.$1,
                        child: InkWell(
                          onTap: () {
                            t.preset = e.key;
                            t.primary = e.value.$2;
                            t.second = e.value.$3;
                            engine.save();
                          },
                          borderRadius: BorderRadius.circular(99),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(colors: [Color(e.value.$2), Color(e.value.$3)]),
                              border: Border.all(color: t.preset == e.key ? pal.ink : Colors.transparent, width: 3),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Tile(
                icon: Icons.format_size_rounded,
                title: 'Text size',
                sub: '${t.textScale}%',
                trailing: SizedBox(
                  width: 180,
                  child: Slider(
                    value: t.textScale.toDouble(),
                    min: 80,
                    max: 150,
                    divisions: 7,
                    onChanged: (v) {
                      t.textScale = v.round();
                      engine.save();
                    },
                  ),
                ),
              ),
              SwitchTile(
                icon: Icons.motion_photos_off_rounded,
                title: 'Calm motion',
                sub: 'Fewer animations (the system’s Reduce motion is followed too)',
                value: t.calm,
                onChanged: (v) {
                  t.calm = v;
                  engine.save();
                },
              ),
            ]),
          ],
        );
      case 'about':
        return _About();
    }
    return const SizedBox();
  }
}

class _About extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final s = engine.settings;
    final u = updates;
    final pal = context.pal;
    Widget card(List<Widget> c) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Box(
        padding: const EdgeInsets.all(4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: c),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        card([
          Tile(lead: const Logo(size: 40), title: 'FluidLink $kVersion', sub: 'Last checked: ${s.lastUpdateCheck == null ? 'never' : agoText(s.lastUpdateCheck!)} · ${u.kind.name}'),
          if (u.status == 'available' && u.available != null) ...[
            Tile(icon: Icons.system_update_rounded, title: 'FluidLink ${u.available!.version} is ready${u.available!.beta ? ' (beta)' : ''}', sub: u.available!.notes, subLines: 6),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Wrap(
                spacing: 8,
                children: [
                  if (u.managerCommand != null) Btn.p('Update now', onTap: u.install) else Btn.p('Download and check', onTap: u.download),
                  Btn.t('Release notes', onTap: () => launchUrl(Uri.parse('https://github.com/$kRepo/releases/tag/v${u.available!.version}'))),
                ],
              ),
            ),
          ],
          if (u.status == 'downloading')
            Padding(
              padding: const EdgeInsets.all(12),
              child: LinearProgressIndicator(value: u.progress == 0 ? null : u.progress),
            ),
          if (u.status == 'verified') ...[
            Tile(
              lead: Icon(Icons.verified_rounded, color: pal.ok),
              title: 'Download checked',
              sub: u.verification,
              subLines: 3,
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Btn.p('Install and restart', onTap: u.install),
            ),
          ],
          if (u.status == 'uptodate')
            Tile(
              lead: Icon(Icons.check_circle_rounded, color: pal.ok),
              title: 'You have the latest version',
            ),
          if (u.status == 'failed' && u.error != null)
            Tile(
              lead: Icon(Icons.error_outline_rounded, color: pal.err),
              title: 'Update problem',
              sub: u.error,
              subLines: 4,
            ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Btn(u.status == 'checking' ? 'Checking…' : 'Check for updates', icon: Icons.refresh_rounded, onTap: u.status == 'checking' ? null : () => u.check(manual: true)),
          ),
        ]),
        card([
          SwitchTile(
            icon: Icons.update_rounded,
            title: 'Check for updates automatically',
            value: s.checkUpdates,
            onChanged: (v) {
              s.checkUpdates = v;
              engine.save();
            },
          ),
          Tile(
            icon: Icons.schedule_rounded,
            title: 'How often',
            trailing: PopupMenuButton<String>(
              initialValue: s.updateEvery,
              onSelected: (v) {
                s.updateEvery = v;
                engine.save();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'daily', child: Text('Daily')),
                PopupMenuItem(value: 'weekly', child: Text('Weekly')),
                PopupMenuItem(value: 'manual', child: Text('Only when I check')),
              ],
              child: Padding(padding: const EdgeInsets.all(8), child: Text({'daily': 'Daily', 'weekly': 'Weekly', 'manual': 'Only when I check'}[s.updateEvery]!)),
            ),
          ),
          SwitchTile(
            icon: Icons.download_rounded,
            title: 'Download updates automatically',
            sub: 'Then ask before installing',
            value: s.autoDownload,
            onChanged: (v) {
              s.autoDownload = v;
              engine.save();
            },
          ),
          SwitchTile(
            icon: Icons.science_rounded,
            title: 'Beta versions',
            sub: 'Get pre-releases early',
            value: s.beta,
            onChanged: (v) {
              s.beta = v;
              engine.save();
            },
          ),
        ]),
        card([
          Tile(icon: Icons.key_rounded, title: 'Release key', sub: 'FluidLink Releases · ${kReleaseFingerprint.replaceAllMapped(RegExp(r'.{4}'), (m) => '${m[0]} ').trim()}', subLines: 3),
          const Tile(icon: Icons.android_rounded, title: 'Android signing certificate (SHA-256)', sub: 'db2ae52ecb6f62a8830f369438293a5d87525273c76aaad6acec4587d7cd7e91', subLines: 3),
          Tile(icon: Icons.verified_user_rounded, title: 'How to check a download', onTap: () => launchUrl(Uri.parse('https://github.com/$kRepo/blob/main/docs/verify.md'))),
          Tile(
            icon: Icons.bug_report_rounded,
            title: 'Copy diagnostics',
            sub: 'No names, addresses or keys',
            onTap: () {
              Clipboard.setData(ClipboardData(text: engine.diagnostics()));
              snack(context, 'Diagnostics copied');
            },
          ),
          Tile(
            icon: Icons.gavel_rounded,
            title: 'Licenses',
            sub: 'FluidLink is Apache-2.0. Uses scrcpy-server (Apache-2.0) and libmpv.',
            onTap: () => showLicensePage(context: context, applicationName: 'FluidLink', applicationVersion: kVersion),
          ),
        ]),
      ],
    );
  }
}
