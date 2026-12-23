import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../app.dart';
import '../core/editors.dart';
import '../core/engine.dart';
import '../core/util.dart';
import 'layout.dart';
import 'peer_image.dart';
import 'theme.dart';
import 'widgets.dart';

/// Watches edited copies for as long as FluidLink is open, so saves keep going back.
final _watches = <String, EditWatch>{};

class PhotosPage extends StatefulWidget {
  const PhotosPage({super.key});
  @override
  State<PhotosPage> createState() => _PhotosPageState();
}

class _PhotosPageState extends State<PhotosPage> {
  final List<Map> items = [];
  int total = 0;
  bool loading = false;
  String? error;
  String? _for;
  String filter = 'All';
  double tile = 128;
  final Set<String> sel = {};
  int? anchor;
  StreamSubscription<Map>? _sub;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 1200) _more();
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _reset(PeerConn c) async {
    _for = c.peer.id;
    items.clear();
    sel.clear();
    total = 0;
    await _sub?.cancel();
    _sub = c.changes.where((e) => e['type'] == 'photo').listen((_) => _refreshTop(c));
    await _more();
  }

  Future<void> _more() async {
    final c = engine.selected;
    if (c == null || loading || (total > 0 && items.length >= total)) return;
    setState(() => loading = true);
    try {
      final r = await c.get('/v1/photos', {'offset': '${items.length}', 'limit': '300'}) as Map;
      if (!mounted) return;
      setState(() {
        total = (r['total'] as num).toInt();
        items.addAll(List<Map>.from(r['items'] ?? const []));
        error = null;
      });
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
    if (mounted) setState(() => loading = false);
  }

  /// New photos on the phone show up here within seconds.
  Future<void> _refreshTop(PeerConn c) async {
    try {
      final r = await c.get('/v1/photos', {'offset': '0', 'limit': '${items.length.clamp(300, 2000)}'}) as Map;
      if (!mounted) return;
      setState(() {
        total = (r['total'] as num).toInt();
        items
          ..clear()
          ..addAll(List<Map>.from(r['items'] ?? const []));
        sel.removeWhere((k) => !items.any((i) => i['path'] == k));
      });
    } catch (_) {}
  }

  List<Map> get shown => switch (filter) {
    'Photos' => items.where((i) => i['video'] != true).toList(),
    'Videos' => items.where((i) => i['video'] == true).toList(),
    'Screenshots' => items.where((i) => '${i['path']}'.toLowerCase().contains('screenshot')).toList(),
    _ => items,
  };

  void _tap(List<Map> list, int i) {
    final hw = HardwareKeyboard.instance;
    final path = '${list[i]['path']}';
    if (hw.isShiftPressed && anchor != null) {
      final a = anchor!.clamp(0, list.length - 1), b = i;
      for (var k = a < b ? a : b; k <= (a < b ? b : a); k++) {
        sel.add('${list[k]['path']}');
      }
      setState(() {});
      return;
    }
    if (hw.isControlPressed || hw.isMetaPressed || sel.isNotEmpty) {
      setState(() => sel.contains(path) ? sel.remove(path) : sel.add(path));
      anchor = i;
      return;
    }
    anchor = i;
    Navigator.of(context).push(fade(PhotoViewer(conn: engine.selected!, list: list, index: i, onChanged: () => _refreshTop(engine.selected!))));
  }

  @override
  Widget build(BuildContext context) => Watch(
    builder: (context) {
      final c = engine.selected;
      if (c == null) return const Empty(icon: Icons.photo_library_rounded, title: 'No device linked yet');
      if (!c.online)
        return Empty(
          icon: Icons.cloud_off_rounded,
          title: '${c.peer.name} is offline',
          text: 'Its photos show up here when it’s back.',
          actions: [Btn('Reconnect', onTap: c.poke)],
        );
      if (_for != c.peer.id) {
        _for = c.peer.id;
        afterBuild(() => _reset(c));
      }
      final pal = context.pal;
      final list = shown;
      if (error != null && items.isEmpty) {
        final denied = error!.contains('doesn’t share');
        return Empty(
          icon: denied ? Icons.lock_rounded : Icons.error_outline_rounded,
          title: denied ? '${c.peer.name} doesn’t share photos' : 'Couldn’t load photos',
          text: denied ? 'Turn on Photos for this computer in FluidLink on the phone.' : error,
          actions: [Btn('Try again', onTap: () => _reset(c))],
        );
      }
      final bar = sel.isEmpty
          ? Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final f in ['All', 'Photos', 'Videos', 'Screenshots']) Pill(f, on: filter == f, onTap: () => setState(() => filter = f)),
                Mut('${countText(total)} items'),
                if (!context.shape.short && context.shape != WindowShape.narrowTall)
                  SizedBox(
                    width: 160,
                    child: Slider(value: tile, min: 80, max: 260, onChanged: (v) => setState(() => tile = v)),
                  ),
              ],
            )
          : Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                IconBtn(Icons.close_rounded, tip: 'Clear selection', onTap: () => setState(sel.clear)),
                Text(
                  '${sel.length} selected',
                  style: TextStyle(fontWeight: FontWeight.w600, color: pal.ink),
                ),
                Btn('Save to computer', icon: Icons.download_rounded, small: true, onTap: () => saveToComputer(context, c, sel.toList())),
                if (sel.length == 1) Btn('Edit', icon: Icons.edit_rounded, small: true, onTap: () => editPhoto(context, c, sel.first)),
                Btn('Move', icon: Icons.drive_file_move_rounded, small: true, onTap: () => movePhotos(context, c, sel.toList(), () => _refreshTop(c))),
                Btn(
                  'Delete',
                  icon: Icons.delete_rounded,
                  small: true,
                  kind: BtnKind.danger,
                  onTap: () async {
                    final paths = sel.toList();
                    setState(sel.clear);
                    await deletePhotos(context, c, paths, () => _refreshTop(c));
                  },
                ),
                Btn.t('Select all', small: true, onTap: () => setState(() => sel.addAll(list.map((i) => '${i['path']}')))),
              ],
            );
      // Grouped by day.
      final groups = <String, List<int>>{};
      for (var i = 0; i < list.length; i++) {
        final d = list[i]['date'] is num ? dayText(DateTime.fromMillisecondsSinceEpoch((list[i]['date'] as num).toInt())) : '';
        (groups[d] ??= []).add(i);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(padding: EdgeInsets.fromLTRB(pagePad(context).left, 0, pagePad(context).right, 8), child: bar),
          Expanded(
            child: items.isEmpty && loading
                ? const Center(child: CircularProgressIndicator())
                : list.isEmpty
                ? const Empty(icon: Icons.photo_outlined, title: 'No photos here')
                : CustomScrollView(
                    key: const PageStorageKey('photos'),
                    controller: _scroll,
                    slivers: [
                      for (final g in groups.entries) ...[
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(pagePad(context).left, 10, pagePad(context).right, 6),
                          sliver: SliverToBoxAdapter(
                            child: Text(
                              g.key,
                              style: TextStyle(fontWeight: FontWeight.w700, color: pal.mut, fontSize: 13),
                            ),
                          ),
                        ),
                        SliverPadding(
                          padding: EdgeInsets.symmetric(horizontal: pagePad(context).left),
                          sliver: SliverGrid(
                            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: context.shape == WindowShape.narrowTall ? 120 : tile, mainAxisSpacing: 3, crossAxisSpacing: 3),
                            delegate: SliverChildBuilderDelegate((context, k) {
                              final i = g.value[k];
                              final it = list[i];
                              final path = '${it['path']}';
                              final on = sel.contains(path);
                              return GestureDetector(
                                onTap: () => _tap(list, i),
                                onLongPress: () => setState(() => on ? sel.remove(path) : sel.add(path)),
                                onSecondaryTap: () => setState(() => on ? sel.remove(path) : sel.add(path)),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: Image(
                                        image: PeerImage(c, '/v1/photos/thumb', {'id': '${it['id']}', 'path': path, 'size': '256'}),
                                        fit: BoxFit.cover,
                                        gaplessPlayback: true,
                                        errorBuilder: (_, _, _) => Container(
                                          color: pal.s2,
                                          child: Icon(it['video'] == true ? Icons.movie_rounded : Icons.image_rounded, color: pal.mut),
                                        ),
                                        frameBuilder: (_, child, frame, sync) => frame == null && !sync ? Container(color: pal.s2) : child,
                                      ),
                                    ),
                                    if (it['video'] == true) const Positioned(right: 4, bottom: 4, child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 20)),
                                    if (on)
                                      Container(
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: pal.p, width: 3),
                                          color: pal.p.withValues(alpha: .25),
                                        ),
                                      ),
                                    if (on) Positioned(left: 6, top: 6, child: Icon(Icons.check_circle_rounded, color: pal.p)),
                                  ],
                                ),
                              );
                            }, childCount: g.value.length),
                          ),
                        ),
                      ],
                      if (loading)
                        const SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.all(20),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                        ),
                      const SliverToBoxAdapter(child: SizedBox(height: 20)),
                    ],
                  ),
          ),
        ],
      );
    },
  );
}

/// Downloads photos into the computer's save folder (Pictures/FluidLink by default).
Future<void> saveToComputer(BuildContext context, PeerConn c, List<String> paths) async {
  final dir = engine.saveFolder;
  var done = 0;
  String? last;
  for (final path in paths) {
    try {
      last = await c.download('/v1/photos/full', {'path': path}, p.join(dir, p.basename(path)));
      done++;
    } catch (e) {
      if (context.mounted) snack(context, '$e');
    }
  }
  if (context.mounted && done > 0) snack(context, 'Saved $done to ${p.basename(dir)}', icon: Icons.download_done_rounded, action: 'Show', onAction: () => Editors.reveal(last!));
}

/// Opens a copy in the chosen editor; every save goes back to the phone as a new version.
Future<void> editPhoto(BuildContext context, PeerConn c, String path) async {
  var editor = engine.settings.editor;
  if (editor == 'ask') {
    final list = await Editors.installed();
    if (!context.mounted) return;
    var remember = true;
    final pick = await showSheet<String>(
      context,
      (s) => StatefulBuilder(
        builder: (s, set) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SheetTitle('Open with'),
            for (final e in list) Tile(icon: e.id == 'system' ? Icons.open_in_new_rounded : Icons.brush_rounded, title: e.name, onTap: () => Navigator.of(s).pop(e.id)),
            CheckboxListTile(
              value: remember,
              onChanged: (v) => set(() => remember = v ?? true),
              title: const Text('Always use this (change it in Settings)'),
              controlAffinity: ListTileControlAffinity.leading,
            ),
          ],
        ),
      ),
    );
    if (pick == null) return;
    editor = pick;
    if (remember) {
      engine.settings.editor = pick;
      await engine.save();
    }
  }
  final tmp = Directory(p.join((await getTemporaryDirectory()).path, 'FluidLink edits', c.peer.id.substring(0, 8)));
  await tmp.create(recursive: true);
  final local = p.join(tmp.path, p.basename(path));
  if (File(local).existsSync()) await File(local).delete();
  final got = await c.download('/v1/photos/full', {'path': path}, local);
  _watches.remove(got)?.cancel();
  _watches[got] = EditWatch(File(got), () async {
    try {
      final dir = p.dirname(path);
      final base = p.basenameWithoutExtension(path), ext = p.extension(path);
      final target = engine.settings.editsAsCopy ? p.join(dir, '$base (edited)$ext').replaceAll('\\', '/') : path;
      await c.upload(got, target, overwrite: true);
      messengerKey.currentState?.showSnackBar(SnackBar(content: Text('Saved your edit to ${c.peer.name}${engine.settings.editsAsCopy ? ' as a new version' : ''}')));
    } catch (e) {
      messengerKey.currentState?.showSnackBar(SnackBar(content: Text('Couldn’t save the edit: $e')));
    }
  });
  await Editors.open(got, editor);
  if (context.mounted) snack(context, 'Opened in your editor. Save there and it goes back to ${c.peer.name}.', icon: Icons.edit_rounded);
}

Future<void> movePhotos(BuildContext context, PeerConn c, List<String> paths, VoidCallback done) async {
  final folders = ['DCIM/Camera', 'Pictures', 'Pictures/Screenshots', 'Download', 'Documents'];
  final ctl = TextEditingController(text: 'Pictures/');
  final to = await showSheet<String>(
    context,
    (s) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetTitle('Move ${paths.length} to'),
        for (final f in folders) Tile(icon: Icons.folder_rounded, title: f, onTap: () => Navigator.of(s).pop(f)),
        const SizedBox(height: 8),
        Field(label: 'Or another folder on the phone', controller: ctl),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: Btn.p('Move', onTap: () => Navigator.of(s).pop(ctl.text)),
        ),
      ],
    ),
  );
  if (to == null || to.trim().isEmpty) return;
  try {
    await c.post('/v1/fs/op', {'op': 'mkdir', 'path': to}).catchError((_) => null);
    final r = await c.post('/v1/fs/op', {'op': 'move', 'paths': paths, 'to': to.trim()}) as Map;
    done();
    final moved = List<Map>.from(r['done'] ?? const []);
    if (context.mounted) {
      snack(
        context,
        'Moved ${moved.length} to $to',
        action: 'Undo',
        onAction: () async {
          for (final m in moved) {
            await c.post('/v1/fs/op', {
              'op': 'move',
              'paths': [m['to']],
              'to': p.dirname('${m['from']}'),
            });
          }
          done();
        },
      );
    }
  } catch (e) {
    if (context.mounted) snack(context, '$e');
  }
}

Future<void> deletePhotos(BuildContext context, PeerConn c, List<String> paths, VoidCallback done) async {
  try {
    final r = await c.post('/v1/photos/delete', {'paths': paths}) as Map;
    done();
    if (context.mounted) {
      snack(
        context,
        'Deleted ${paths.length}. They stay in FluidLink’s trash on the phone for 30 days.',
        action: 'Undo',
        onAction: () async {
          await c.post('/v1/photos/restore', {'trashed': r['trashed']});
          done();
        },
      );
    }
  } catch (e) {
    if (context.mounted) snack(context, '$e');
  }
}

/// One photo at a time, with the arrow keys, and the same actions as the grid.
class PhotoViewer extends StatefulWidget {
  final PeerConn conn;
  final List<Map> list;
  final int index;
  final VoidCallback onChanged;
  const PhotoViewer({super.key, required this.conn, required this.list, required this.index, required this.onChanged});
  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  late int i = widget.index;
  Map get it => widget.list[i];

  void _go(int d) => setState(() => i = (i + d).clamp(0, widget.list.length - 1));

  @override
  Widget build(BuildContext context) {
    final c = widget.conn;
    final path = '${it['path']}';
    final video = it['video'] == true;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _go(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _go(1),
        const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).pop(),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: Text(p.basename(path), style: const TextStyle(fontSize: 16)),
            actions: [
              IconButton(tooltip: 'Edit in your editor', icon: const Icon(Icons.edit_rounded), onPressed: video ? null : () => editPhoto(context, c, path)),
              IconButton(tooltip: 'Save to computer', icon: const Icon(Icons.download_rounded), onPressed: () => saveToComputer(context, c, [path])),
              IconButton(tooltip: 'Move', icon: const Icon(Icons.drive_file_move_rounded), onPressed: () => movePhotos(context, c, [path], widget.onChanged)),
              IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_rounded),
                onPressed: () async {
                  Navigator.of(context).pop();
                  await deletePhotos(context, c, [path], widget.onChanged);
                },
              ),
            ],
          ),
          body: GestureDetector(
            onHorizontalDragEnd: (d) => _go((d.primaryVelocity ?? 0) < 0 ? 1 : -1),
            child: Stack(
              fit: StackFit.expand,
              children: [
                InteractiveViewer(
                  maxScale: 8,
                  child: Image(
                    key: ValueKey(path),
                    image: PeerImage(c, video ? '/v1/photos/thumb' : '/v1/photos/full', video ? {'id': '${it['id']}', 'path': path, 'size': '1024'} : {'path': path}),
                    fit: BoxFit.contain,
                    loadingBuilder: (_, child, prog) => prog == null
                        ? child
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              Image(image: PeerImage(c, '/v1/photos/thumb', {'id': '${it['id']}', 'path': path, 'size': '256'}), fit: BoxFit.contain),
                              const Center(child: CircularProgressIndicator()),
                            ],
                          ),
                    errorBuilder: (_, e, _) => const Center(
                      child: Text('Couldn’t show this one', style: TextStyle(color: Colors.white70)),
                    ),
                  ),
                ),
                if (video)
                  Center(
                    child: FilledButton.icon(
                      onPressed: () async {
                        final dir = await getTemporaryDirectory();
                        final f = await c.download('/v1/photos/full', {'path': path}, p.join(dir.path, 'FluidLink', p.basename(path)));
                        await Editors.open(f, 'system');
                      },
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Play'),
                    ),
                  ),
                if (i > 0)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      onPressed: () => _go(-1),
                      icon: const Icon(Icons.chevron_left_rounded, color: Colors.white, size: 40),
                    ),
                  ),
                if (i < widget.list.length - 1)
                  Align(
                    alignment: Alignment.centerRight,
                    child: IconButton(
                      onPressed: () => _go(1),
                      icon: const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 40),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
