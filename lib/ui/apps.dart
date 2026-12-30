import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../core/engine.dart';
import '../core/util.dart';
import '../mirror/adb.dart';
import '../mirror/manager.dart';
import 'layout.dart';
import 'notifs.dart';
import 'screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// The phone's apps. Each opens in a window of its own on a virtual screen (Android 10 and
/// later), so the phone stays free; right-click to pin one or add it to the app menu.
class AppsPage extends StatefulWidget {
  const AppsPage({super.key});
  @override
  State<AppsPage> createState() => _AppsPageState();
}

class _AppsPageState extends State<AppsPage> {
  List<Map> apps = [];
  String? _for;
  bool loading = false;
  bool windows = true; // set up for apps in their own windows
  String? error;
  String q = '';
  String filter = 'All';

  Future<void> _load(PeerConn c) async {
    _for = c.peer.id;
    setState(() => loading = true);
    if (isDesktop) unawaited(_checkSetup(c));
    try {
      final r = await c.get('/v1/apps') as List;
      final l = List<Map>.from(r)..sort((a, b) => '${a['name']}'.toLowerCase().compareTo('${b['name']}'.toLowerCase()));
      if (mounted)
        setState(() {
          apps = l;
          loading = false;
          error = null;
        });
    } catch (e) {
      if (mounted)
        setState(() {
          error = '$e';
          loading = false;
        });
    }
  }

  Future<bool> _checkSetup(PeerConn c) async {
    final ok = await mirrors.stateFor(c) == AdbState.ready;
    if (mounted && _for == c.peer.id && ok != windows) setState(() => windows = ok);
    return ok;
  }

  /// Single apps need developer options on the phone; its whole screen doesn't.
  void _needsSetup(PeerConn c, String name) => showSheet(
    context,
    (s) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetTitle('$name can’t open in its own window yet'),
        Tile(
          icon: Icons.smartphone_rounded,
          title: 'Show the whole screen instead',
          sub: '${c.peer.name} asks you to allow it, then you open $name there',
          subLines: 2,
          onTap: () {
            Navigator.of(s).pop();
            mirrors.openWindow(c.peer, label: c.peer.name);
          },
        ),
        Tile(
          icon: Icons.build_rounded,
          title: 'Set up single app windows',
          sub: 'Once, with developer options on the phone',
          onTap: () {
            Navigator.of(s).pop();
            openAppWindowsSetup(c);
          },
        ),
      ],
    ),
  );

  String _key(PeerConn c, String pkg) => '${c.peer.id}/$pkg';

  Future<void> _open(PeerConn c, String pkg, String name) async {
    if (!isDesktop) {
      snack(context, 'Apps open in windows on your computer');
      return;
    }
    final ok = await _checkSetup(c);
    if (!mounted) return;
    if (!ok) return _needsSetup(c, name);
    final rec = engine.settings.recentApps..remove(_key(c, pkg));
    rec.insert(0, _key(c, pkg));
    if (rec.length > 12) rec.removeLast();
    unawaited(engine.save());
    final sdk = (c.status['sdk'] as num?)?.toInt() ?? 0;
    if (sdk > 0 && sdk < 29) {
      // Older Android: no virtual screens, so the app opens on the phone's screen.
      await Adb.run(['shell', 'monkey', '-p', pkg, '-c', 'android.intent.category.LAUNCHER', '1'], serial: c.peer.adbSerial);
      await mirrors.openWindow(c.peer, label: c.peer.name);
      return;
    }
    await mirrors.openWindow(c.peer, app: pkg, label: name);
  }

  Future<void> _shortcut(PeerConn c, String? pkg, String name) async {
    List<int>? icon;
    if (pkg != null) {
      try {
        final rs = await c.client!.download('/v1/appicon', {'pkg': pkg});
        icon = [await for (final chunk in rs) ...chunk];
      } catch (_) {}
    }
    final msg = await mirrors.addShortcut(c.peer, app: pkg, label: name, iconPng: icon);
    if (mounted) snack(context, msg, icon: Icons.push_pin_rounded);
  }

  void _menu(PeerConn c, String? pkg, String name) {
    final pinned = pkg != null && engine.settings.pinnedApps.contains(_key(c, pkg));
    final tb = Platform.isWindows
        ? 'taskbar'
        : Platform.isMacOS
        ? 'Dock'
        : 'panel';
    showSheet(
      context,
      (s) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetTitle(name),
          Tile(
            icon: Icons.open_in_new_rounded,
            title: 'Open in a window',
            onTap: () {
              Navigator.of(s).pop();
              pkg == null ? mirrors.openWindow(c.peer, label: name) : _open(c, pkg, name);
            },
          ),
          Tile(
            icon: Icons.push_pin_rounded,
            title: 'Add to app menu and desktop',
            sub: 'Then pin it to your $tb like any app',
            onTap: () {
              Navigator.of(s).pop();
              _shortcut(c, pkg, name);
            },
          ),
          if (pkg != null)
            Tile(
              icon: pinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
              title: pinned ? 'Unpin from the top' : 'Pin to the top here',
              onTap: () {
                Navigator.of(s).pop();
                final l = engine.settings.pinnedApps;
                pinned ? l.remove(_key(c, pkg)) : l.add(_key(c, pkg));
                engine.save();
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Watch(
    builder: (context) {
      final c = engine.selected;
      if (c == null) return const Empty(icon: Icons.apps_rounded, title: 'No device linked yet');
      if (!c.online)
        return Empty(
          icon: Icons.cloud_off_rounded,
          title: '${c.peer.name} is offline',
          text: 'Its apps show up here when it’s back.',
          actions: [Btn('Reconnect', onTap: c.poke)],
        );
      if (!c.can('apps')) return Empty(icon: Icons.apps_rounded, title: 'Apps from ${c.peer.name} are coming later', text: 'Opening apps in windows works with Android phones and tablets for now.');
      if (_for != c.peer.id) {
        _for = c.peer.id;
        afterBuild(() => _load(c));
      }
      final pal = context.pal;
      var list = apps;
      final total = list.length;
      if (filter == 'Pinned') list = list.where((a) => engine.settings.pinnedApps.contains(_key(c, '${a['pkg']}'))).toList();
      if (filter == 'Recent') {
        final rec = engine.settings.recentApps.where((k) => k.startsWith('${c.peer.id}/')).map((k) => k.split('/').last).toList();
        list = [for (final r in rec) ...list.where((a) => a['pkg'] == r)];
      }
      if (q.isNotEmpty) list = list.where((a) => '${a['name']}'.toLowerCase().contains(q.toLowerCase())).toList();
      final tile = context.shape == WindowShape.narrowTall ? 92.0 : 108.0;
      Widget appTile(String? pkg, String name, Widget icon) => SizedBox(
        width: tile,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => pkg == null ? mirrors.openWindow(c.peer, label: name) : _open(c, pkg, name),
            onSecondaryTap: () => _menu(c, pkg, name),
            onLongPress: () => _menu(c, pkg, name),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              child: Column(
                children: [
                  Stack(
                    children: [
                      icon,
                      if (pkg != null && engine.settings.pinnedApps.contains(_key(c, pkg))) Positioned(right: 0, top: 0, child: Icon(Icons.push_pin_rounded, size: 16, color: pal.p2)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    name,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: pal.ink, height: 1.2),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      final pinnedTop = engine.settings.pinnedApps.where((k) => k.startsWith('${c.peer.id}/')).map((k) => k.split('/').last).toList();
      return ListView(
        key: const PageStorageKey('apps'),
        padding: pagePad(context),
        children: [
          if (windows)
            Note(
              icon: Icons.open_in_new_rounded,
              text: 'Apps open in their own windows next to your other apps, on their own virtual screen, so you can keep using the phone. Right-click one to add it to your app menu or desktop.',
            )
          else
            Note(
              icon: Icons.open_in_new_rounded,
              text: 'Opening an app in its own window needs a one-time setup with developer options on the phone. The whole screen works without it.',
              action: Btn.t('Set up', onTap: () => openAppWindowsSetup(c)),
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SearchField(hint: 'Search ${countText(total)} apps', onChanged: (v) => setState(() => q = v)),
              for (final f in ['All', 'Pinned', 'Recent']) Pill(f, on: filter == f, onTap: () => setState(() => filter = f)),
              Mut(list.length == total ? '${countText(total)} apps' : 'Showing ${countText(list.length)} of ${countText(total)}'),
            ],
          ),
          const SizedBox(height: 8),
          if (filter == 'All' && q.isEmpty) ...[
            const Sec('The whole screen'),
            Wrap(
              children: [
                appTile(null, c.peer.name, Ico(deviceIcon(c.peer.kind), color: pal.p, size: 56)),
                for (final pkg in pinnedTop)
                  if (apps.any((a) => a['pkg'] == pkg)) appTile(pkg, '${apps.firstWhere((a) => a['pkg'] == pkg)['name']}', AppIcon(conn: c, pkg: pkg, size: 56)),
              ],
            ),
            const Sec('All apps'),
          ],
          if (loading && apps.isEmpty)
            const Padding(
              padding: EdgeInsets.all(30),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (error != null) Note(icon: Icons.error_outline_rounded, tint: pal.err, text: error!),
          if (!loading && list.isEmpty && error == null)
            Empty(
              icon: Icons.search_off_rounded,
              title: q.isEmpty ? 'Nothing here yet' : 'No apps match “$q”',
              actions: [
                if (q.isNotEmpty || filter != 'All')
                  Btn(
                    'Show all',
                    onTap: () => setState(() {
                      q = '';
                      filter = 'All';
                    }),
                  ),
              ],
            ),
          Wrap(
            children: [for (final a in list) appTile('${a['pkg']}', '${a['name']}', AppIcon(conn: c, pkg: '${a['pkg']}', size: 56))],
          ),
        ],
      );
    },
  );
}
