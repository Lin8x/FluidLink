import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../core/engine.dart';
import 'apps.dart';
import 'files.dart';
import 'home.dart';
import 'layout.dart';
import 'link.dart';
import 'messages.dart';
import 'notifs.dart';
import 'photos.dart';
import 'screen.dart';
import 'settings.dart';
import 'theme.dart';
import 'tools.dart';
import 'widgets.dart';

/// The places in the app, in the order of the mockup's navigation.
enum Place {
  home('Devices', Icons.devices_rounded, null),
  screen('Screen', Icons.cast_rounded, 'screen'),
  apps('Apps', Icons.apps_rounded, 'apps'),
  photos('Photos', Icons.photo_library_rounded, 'photos'),
  files('Files', Icons.folder_rounded, 'files'),
  messages('Messages', Icons.chat_rounded, 'messages'),
  tools('Tools', Icons.widgets_rounded, 'tools'),
  settings('Settings', Icons.settings_rounded, null),
  more('More', Icons.menu_rounded, null);

  final String label;
  final IconData icon;
  final String? cap;
  const Place(this.label, this.icon, this.cap);
}

/// Lets any screen switch place (the "Mirror screen" button on Devices, the command palette).
class ShellCtl extends ChangeNotifier {
  Place place = Place.home;
  bool notifOpen = false;
  void go(Place p) {
    place = p;
    notifyListeners();
  }

  void toggleNotifs([bool? on]) {
    notifOpen = on ?? !notifOpen;
    notifyListeners();
  }
}

final shell = ShellCtl();

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  // Every page keeps its state (scroll, selection, typed text) when the window changes shape:
  // the pages live under one GlobalKey that moves between the layouts.
  final _pagesKey = GlobalKey();
  final _notifKey = GlobalKey();
  final Map<Place, Widget> _built = {};

  @override
  void initState() {
    super.initState();
    shell.addListener(_changed);
  }

  @override
  void dispose() {
    shell.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  Widget _page(Place p) => switch (p) {
    Place.home => const HomePage(),
    Place.screen => const ScreenPage(),
    Place.apps => const AppsPage(),
    Place.photos => const PhotosPage(),
    Place.files => const FilesPage(),
    Place.messages => const MessagesPage(),
    Place.tools => const ToolsPage(),
    Place.settings => const SettingsPage(),
    Place.more => const MorePage(),
  };

  Widget _pages() {
    // Pages are built the first time they're opened, then kept.
    _built.putIfAbsent(shell.place, () => _page(shell.place));
    final order = Place.values.where(_built.containsKey).toList();
    return KeyedSubtree(
      key: _pagesKey,
      child: IndexedStack(
        index: order.indexOf(shell.place),
        sizing: StackFit.expand,
        children: [
          for (final p in order)
            TickerMode(
              enabled: p == shell.place,
              child: KeyedSubtree(key: ValueKey(p), child: _built[p]!),
            ),
        ],
      ),
    );
  }

  bool _enabled(Place p, PeerConn? c) => p.cap == null || (p == Place.screen && Platform.isAndroid && c != null) || (c != null && (c.can(p.cap!) || (!c.online && _offlineCaps(c).contains(p.cap))));

  /// What a device can do when it's offline (so its pages still show "offline").
  List<String> _offlineCaps(PeerConn c) => c.peer.phoneLike ? ['screen', 'apps', 'photos', 'files', 'messages', 'tools'] : ['files', 'photos', 'tools'];

  @override
  Widget build(BuildContext context) {
    final s = context.shape;
    final pal = context.pal;
    return Watch(
      builder: (context) {
        final c = engine.selected;
        final body = Column(
          children: [
            _Header(place: shell.place),
            Expanded(child: _pages()),
          ],
        );
        final notifs = s.threePane && shell.notifOpen
            ? SizedBox(
                width: Breakpoints.sidePane,
                child: KeyedSubtree(key: _notifKey, child: const NotifPanel()),
              )
            : null;
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.keyK, control: true): () => openPalette(context),
            const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () => openPalette(context),
            // Send this computer's clipboard to the selected device.
            const SingleActivator(LogicalKeyboardKey.keyC, control: true, shift: true): () {
              final c = engine.selected;
              if (c != null && c.online) sendClipboardTo(context, c);
            },
          },
          child: Focus(
            autofocus: true,
            child: Scaffold(
              backgroundColor: pal.bg,
              body: SafeArea(
                child: ShapeFade(
                  shape: s,
                  child: s.bottomNav
                      ? body
                      : Row(
                          children: [
                            _SideNav(compact: !s.sidebar, current: shell.place, enabled: (p) => _enabled(p, c)),
                            Expanded(child: body),
                            ?notifs,
                          ],
                        ),
                ),
              ),
              bottomNavigationBar: s.bottomNav ? _BottomNav(current: shell.place) : null,
            ),
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  final Place place;
  const _Header({required this.place});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final s = context.shape;
    final c = engine.selected;
    final title = engine.linked.isEmpty && place == Place.home ? (s.bottomNav ? 'FluidLink' : 'Welcome to FluidLink') : place.label;
    final showDev = c != null && place != Place.home && place != Place.settings && place != Place.more;
    final n = engine.allNotifs.length;
    return Padding(
      padding: EdgeInsets.fromLTRB(s.bottomNav ? 14 : 22, s.short ? 2 : 10, s.bottomNav ? 6 : 14, s.short ? 2 : 6),
      child: Row(
        children: [
          if (s.bottomNav && place == Place.home) ...[const Logo(size: 30), const SizedBox(width: 10)],
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: title,
                    style: TextStyle(fontSize: s.short ? 19 : 24, fontWeight: FontWeight.w600, color: pal.ink),
                  ),
                  if (showDev)
                    TextSpan(
                      text: '  ${c.peer.name}',
                      style: TextStyle(fontSize: 14, color: pal.mut, fontWeight: FontWeight.w500),
                    ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconBtn(Icons.search_rounded, tip: 'Search and commands (Ctrl K)', onTap: () => openPalette(context)),
          IconBtn(
            Icons.notifications_rounded,
            tip: 'Notifications from your devices',
            on: shell.notifOpen,
            badge: n,
            onTap: () {
              if (s.threePane) {
                shell.toggleNotifs();
              } else {
                showNotifSheet(context);
              }
            },
          ),
          const SizedBox(width: 4),
          if (s.bottomNav)
            IconBtn(Icons.add_link_rounded, tip: 'Link a device', onTap: () => openLink(context))
          else
            Btn.p('Link', icon: Icons.add_rounded, small: true, onTap: () => openLink(context)),
        ],
      ),
    );
  }
}

class _SideNav extends StatelessWidget {
  final bool compact;
  final Place current;
  final bool Function(Place) enabled;
  const _SideNav({required this.compact, required this.current, required this.enabled});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final s = context.shape;
    final c = engine.selected;
    final items = [Place.home, Place.screen, Place.apps, Place.photos, Place.files, Place.messages, Place.tools];
    final w = compact ? (s == WindowShape.veryShort ? Breakpoints.compactRailWidth : Breakpoints.railWidth) : Breakpoints.sidebarWidth;
    Widget item(Place p) {
      final on = current == p, en = enabled(p);
      final badge = p == Place.messages ? 0 : 0;
      final icon = Icon(p.icon, color: on ? pal.p2 : (en ? pal.ink : pal.mut), size: 22);
      return Opacity(
        opacity: en ? 1 : .45,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 10, vertical: s.short ? 1 : 2),
          child: Material(
            color: on ? pal.pc : Colors.transparent,
            borderRadius: BorderRadius.circular(compact ? 16 : 999),
            child: InkWell(
              borderRadius: BorderRadius.circular(compact ? 16 : 999),
              onTap: () => shell.go(p),
              child: compact
                  ? Tooltip(
                      message: p.label,
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: s.short ? 6 : 8),
                        child: Column(
                          children: [
                            icon,
                            if (!s.short)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  p.label,
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: on ? pal.p2 : pal.mut),
                                ),
                              ),
                          ],
                        ),
                      ),
                    )
                  : SizedBox(
                      height: 44,
                      child: Row(
                        children: [
                          const SizedBox(width: 14),
                          icon,
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              p.label,
                              style: TextStyle(fontWeight: FontWeight.w600, color: on ? pal.p2 : pal.ink),
                            ),
                          ),
                          if (badge > 0) Text('$badge'),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      );
    }

    return Container(
      width: w,
      color: pal.s1.withValues(alpha: pal.light ? 1 : .55),
      child: Column(
        children: [
          SizedBox(height: s.short ? 4 : 10),
          if (!compact && c != null) _DeviceSwitch(conn: c) else if (!s.short) const Padding(padding: EdgeInsets.only(bottom: 8), child: Logo(size: 34)),
          Expanded(
            child: SingleChildScrollView(child: Column(children: [for (final p in items) item(p)])),
          ),
          item(Place.settings),
          SizedBox(height: s.short ? 4 : 10),
        ],
      ),
    );
  }
}

class _DeviceSwitch extends StatelessWidget {
  final PeerConn conn;
  const _DeviceSwitch({required this.conn});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final c = conn;
    final sub = c.online ? [c.link, if (c.battery != null) '${c.battery}%'].join(' · ') : 'Offline';
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      child: Box(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        color: pal.s2,
        radius: 16,
        onTap: () => _pickDevice(context),
        child: Row(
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
                  Row(
                    children: [
                      Dot(on: c.online),
                      const SizedBox(width: 6),
                      Expanded(child: Mut(sub, size: 12, lines: 1)),
                    ],
                  ),
                ],
              ),
            ),
            Icon(Icons.unfold_more_rounded, color: pal.mut, size: 20),
          ],
        ),
      ),
    );
  }

  void _pickDevice(BuildContext context) {
    showSheet(
      context,
      (c) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const SheetTitle('Your devices'),
          for (final d in engine.linked)
            Tile(
              icon: deviceIcon(d.peer.kind, d.peer.os),
              title: d.peer.name,
              sub: d.online ? '${d.peer.os} · ${d.link}' : 'Offline',
              selected: d.peer.id == engine.selected?.peer.id,
              trailing: Dot(on: d.online),
              onTap: () {
                engine.select(d.peer.id);
                Navigator.of(c).pop();
              },
            ),
          Tile(
            icon: Icons.add_rounded,
            title: 'Link a device',
            onTap: () {
              Navigator.of(c).pop();
              openLink(context);
            },
          ),
        ],
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  final Place current;
  const _BottomNav({required this.current});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    const items = [Place.home, Place.screen, Place.apps, Place.photos, Place.more];
    final inMore = {Place.files, Place.messages, Place.tools, Place.settings, Place.more}.contains(current);
    final sel = inMore ? 4 : items.indexOf(current).clamp(0, 4);
    return NavigationBar(
      backgroundColor: pal.s1,
      indicatorColor: pal.pc,
      selectedIndex: sel,
      height: 68,
      onDestinationSelected: (i) => shell.go(items[i]),
      destinations: [
        for (final p in items)
          NavigationDestination(
            icon: Icon(p.icon, color: pal.mut),
            selectedIcon: Icon(p.icon, color: pal.p2),
            label: p.label,
          ),
      ],
    );
  }
}

/// On phone-shaped windows, the places that don't fit the bottom bar.
class MorePage extends StatelessWidget {
  const MorePage({super.key});
  @override
  Widget build(BuildContext context) => ListView(
    padding: pagePad(context),
    children: [
      for (final p in [Place.files, Place.messages, Place.tools, Place.settings]) Tile(icon: p.icon, title: p.label, trailing: const Icon(Icons.chevron_right_rounded), onTap: () => shell.go(p)),
    ],
  );
}

// ------------------------------------------------------------------ command palette

void openPalette(BuildContext context) {
  final items = <(IconData, String, VoidCallback)>[
    for (final p in Place.values.where((p) => p != Place.more)) (p.icon, 'Go to ${p.label}', () => shell.go(p)),
    (Icons.add_link_rounded, 'Link a device', () => openLink(context)),
    (Icons.notifications_rounded, 'Show notifications', () => showNotifSheet(context)),
    for (final d in engine.linked) (Icons.swap_horiz_rounded, 'Switch to ${d.peer.name}', () => engine.select(d.peer.id)),
    if (engine.selected?.online == true) ...[
      (Icons.ring_volume_rounded, 'Ring ${engine.selected!.peer.name}', () => ringDevice(context, engine.selected!)),
      (Icons.content_paste_go_rounded, 'Send clipboard to ${engine.selected!.peer.name} (Ctrl+Shift+C)', () => sendClipboardTo(context, engine.selected!)),
      (Icons.content_paste_rounded, 'Clipboard settings', () => shell.go(Place.tools)),
      (Icons.cast_rounded, 'Mirror ${engine.selected!.peer.name}', () => shell.go(Place.screen)),
    ],
    (Icons.system_update_rounded, 'Check for updates', () => updates.check(manual: true)),
  ];
  final ctl = TextEditingController();
  showSheet(
    context,
    (c) => StatefulBuilder(
      builder: (c, set) {
        final q = ctl.text.toLowerCase();
        final list = items.where((i) => i.$2.toLowerCase().contains(q)).toList();
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SearchField(hint: 'Search commands', controller: ctl, maxWidth: 600, onChanged: (_) => set(() {})),
            const SizedBox(height: 8),
            for (final i in list.take(12))
              Tile(
                icon: i.$1,
                title: i.$2,
                onTap: () {
                  Navigator.of(c).pop();
                  i.$3();
                },
              ),
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Mut('Nothing matches', align: TextAlign.center),
              ),
          ],
        );
      },
    ),
    maxWidth: 560,
  );
}
