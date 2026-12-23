import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../app.dart';
import '../core/editors.dart';
import '../core/engine.dart';
import '../core/host.dart';
import '../core/util.dart';
import 'layout.dart';
import 'theme.dart';
import 'widgets.dart';

/// One file or folder in either pane.
class Entry {
  final String name;
  final bool dir;
  final int size;
  final DateTime mtime;
  Entry(this.name, this.dir, this.size, this.mtime);
}

/// What's dragged between the panes.
class DragFiles {
  final bool fromDevice;
  final List<String> paths; // device-relative or local absolute
  DragFiles(this.fromDevice, this.paths);
}

final _openWatches = <String, EditWatch>{};

class FilesPage extends StatefulWidget {
  const FilesPage({super.key});
  @override
  State<FilesPage> createState() => _FilesPageState();
}

class _FilesPageState extends State<FilesPage> {
  final devKey = GlobalKey<_PaneState>(), localKey = GlobalKey<_PaneState>();
  bool showLocal = false; // on one-pane windows

  @override
  Widget build(BuildContext context) => Watch(
    builder: (context) {
      final c = engine.selected;
      if (c == null) return const Empty(icon: Icons.folder_rounded, title: 'No device linked yet');
      final pal = context.pal;
      final dev = _Pane(key: devKey, conn: c, other: localKey);
      final local = isDesktop ? _Pane(key: localKey, conn: null, other: devKey) : null;
      if (local != null && context.shape.twoPane) {
        return Padding(
          padding: EdgeInsets.fromLTRB(pagePad(context).left, 0, pagePad(context).right, pagePad(context).bottom),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: dev),
              const SizedBox(width: 12),
              Expanded(child: local),
            ],
          ),
        );
      }
      return Column(
        children: [
          if (local != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: Row(
                children: [
                  Pill(c.peer.name, icon: deviceIcon(c.peer.kind), on: !showLocal, onTap: () => setState(() => showLocal = false)),
                  const SizedBox(width: 8),
                  Pill('This computer', icon: Icons.computer_rounded, on: showLocal, onTap: () => setState(() => showLocal = true)),
                ],
              ),
            ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.fromLTRB(pagePad(context).left, 0, pagePad(context).right, 8),
              // Both panes stay alive, so switching keeps their folder and selection.
              child: IndexedStack(index: showLocal && local != null ? 1 : 0, sizing: StackFit.expand, children: [dev, local ?? const SizedBox()]),
            ),
          ),
          if (local == null) Mut('Your computer’s files show up next to ${c.peer.name}’s in FluidLink on the computer.', size: 12),
          SizedBox(height: pal.light ? 0 : 0),
        ],
      );
    },
  );
}

class _Pane extends StatefulWidget {
  final PeerConn? conn; // null: this computer
  final GlobalKey<_PaneState> other;
  const _Pane({super.key, required this.conn, required this.other});
  @override
  State<_Pane> createState() => _PaneState();
}

class _PaneState extends State<_Pane> {
  String path = '';
  List<Entry> items = [];
  int free = -1;
  bool loading = false;
  String? error;
  final Set<String> sel = {};
  String? _for;
  bool dropping = false;
  String q = '';
  bool hidden = false;

  bool get remote => widget.conn != null;
  String get title => remote ? widget.conn!.peer.name : 'This computer';

  String _abs(String name) => remote ? (path.isEmpty ? name : '$path/$name') : p.join(path, name);

  @override
  void initState() {
    super.initState();
    if (!remote) path = homeDir;
  }

  Future<void> load([String? to]) async {
    final target = to ?? path;
    setState(() => loading = true);
    try {
      if (remote) {
        final r = await widget.conn!.get('/v1/fs/list', {'path': target, if (hidden) 'hidden': '1'}) as Map;
        items = [for (final i in List<Map>.from(r['items'])) Entry('${i['name']}', i['dir'] == true, (i['size'] as num).toInt(), DateTime.fromMillisecondsSinceEpoch((i['mtime'] as num).toInt()))];
        free = (r['free'] as num?)?.toInt() ?? -1;
        path = '${r['path']}';
      } else {
        final l = <Entry>[];
        await for (final e in Directory(target).list(followLinks: false)) {
          final n = p.basename(e.path);
          if (!hidden && n.startsWith('.')) continue;
          try {
            final st = await e.stat();
            l.add(Entry(n, st.type == FileSystemEntityType.directory, st.size, st.modified));
          } catch (_) {}
        }
        l.sort((a, b) => a.dir != b.dir ? (a.dir ? -1 : 1) : a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        items = l;
        path = target;
        free = await freeSpace(target);
      }
      sel.clear();
      error = null;
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => loading = false);
  }

  List<String> get crumbs => remote ? (path.isEmpty ? [] : path.split('/')) : p.split(path);

  void up() {
    if (remote) {
      if (path.isEmpty) return;
      load(path.contains('/') ? path.substring(0, path.lastIndexOf('/')) : '');
    } else {
      final parent = p.dirname(path);
      if (parent != path) load(parent);
    }
  }

  // ------------------------------------------------------------------ actions

  Future<void> _act(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
    await load();
  }

  Future<void> open(Entry e) async {
    if (e.dir) return load(_abs(e.name));
    if (!remote) return Editors.open(_abs(e.name), 'system');
    final c = widget.conn!;
    final tmp = Directory(p.join((await getTemporaryDirectory()).path, 'FluidLink files', c.peer.id.substring(0, 8)));
    await tmp.create(recursive: true);
    final local = p.join(tmp.path, e.name);
    if (File(local).existsSync()) await File(local).delete();
    final rel = _abs(e.name);
    final got = await c.download('/v1/fs/read', {'path': rel}, local);
    if (!isDesktop) {
      await Editors.open(got, 'system');
      return;
    }
    _openWatches.remove(got)?.cancel();
    _openWatches[got] = EditWatch(File(got), () async {
      await c.upload(got, rel, overwrite: true);
      messengerKey.currentState?.showSnackBar(SnackBar(content: Text('Saved ${e.name} to ${c.peer.name}')));
    });
    await Editors.open(got, 'system');
    if (mounted) snack(context, 'Opened ${e.name}. Save it there and it goes back to ${c.peer.name}.');
  }

  static const _textExt = {'.txt', '.md', '.json', '.csv', '.log', '.ini', '.conf', '.yaml', '.yml', '.xml', '.html', '.css', '.js', '.sh', '.py', '.dart', '.kt', '.toml', '.srt'};

  Future<void> editText(Entry e) async {
    final rel = _abs(e.name);
    String text;
    if (remote) {
      final tmp = await getTemporaryDirectory();
      final f = await widget.conn!.download('/v1/fs/read', {'path': rel}, p.join(tmp.path, 'fl-edit-${randomId(4)}'));
      text = await File(f).readAsString();
      await File(f).delete();
    } else {
      text = await File(rel).readAsString();
    }
    final ctl = TextEditingController(text: text);
    if (!mounted) return;
    final save = await Navigator.of(context).push<bool>(
      fade(
        Scaffold(
          appBar: AppBar(
            title: Text(e.name),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Builder(builder: (c) => Btn.p('Save', small: true, onTap: () => Navigator.of(c).pop(true))),
              ),
            ],
          ),
          body: Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: ctl,
              expands: true,
              maxLines: null,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 15),
              decoration: const InputDecoration(border: InputBorder.none),
            ),
          ),
        ),
      ),
    );
    if (save != true) return;
    await _act(() async {
      if (remote) {
        final tmp = await getTemporaryDirectory();
        final f = File(p.join(tmp.path, 'fl-save-${randomId(4)}'))..writeAsStringSync(ctl.text);
        await widget.conn!.upload(f.path, rel, overwrite: true);
        await f.delete();
      } else {
        await File(rel).writeAsString(ctl.text);
      }
      if (mounted) snack(context, 'Saved ${e.name}');
    });
  }

  Future<void> rename(Entry e) async {
    final n = await askText(context, 'Rename', initial: e.name);
    if (n == null || n.trim().isEmpty || n == e.name) return;
    await _act(() async {
      if (remote) {
        await widget.conn!.post('/v1/fs/op', {'op': 'rename', 'path': _abs(e.name), 'name': n.trim()});
      } else {
        await FileSystemEntity.isDirectory(_abs(e.name)).then((d) => (d ? Directory(_abs(e.name)) : File(_abs(e.name)) as FileSystemEntity).rename(p.join(path, n.trim())));
      }
    });
  }

  Future<void> newFolder() async {
    final n = await askText(context, 'New folder', initial: 'New folder', yes: 'Create');
    if (n == null || n.trim().isEmpty) return;
    await _act(() async {
      if (remote) {
        await widget.conn!.post('/v1/fs/op', {'op': 'mkdir', 'path': _abs(n.trim())});
      } else {
        await Directory(await freeName(p.join(path, n.trim()))).create();
      }
    });
  }

  Future<void> delete(List<String> names) async {
    if (names.isEmpty) return;
    if (remote) {
      final c = widget.conn!;
      Map? r;
      await _act(() async => r = await c.post('/v1/fs/op', {'op': 'delete', 'paths': names.map(_abs).toList()}) as Map);
      if (r != null && mounted) {
        snack(
          context,
          'Deleted ${names.length}. Kept in FluidLink’s trash on ${c.peer.name} for 30 days.',
          action: 'Undo',
          onAction: () => _act(() => c.post('/v1/fs/op', {'op': 'restore', 'trashed': r!['trashed']})),
        );
      }
    } else {
      if (!await confirm(context, 'Delete ${names.length == 1 ? names.first : '${names.length} items'}?', 'They’re removed from this computer.', yes: 'Delete', danger: true)) return;
      await _act(() async {
        for (final n in names) {
          final path = _abs(n);
          await (FileSystemEntity.isDirectorySync(path) ? Directory(path) : File(path) as FileSystemEntity).delete(recursive: true);
        }
      });
    }
  }

  /// Copies [paths] from the other pane into this pane's folder.
  Future<void> receive(DragFiles d) async {
    if (d.fromDevice == remote) return; // same side: nothing to copy
    final c = remote ? widget.conn! : widget.other.currentState?.widget.conn;
    if (c == null) return;
    var n = 0;
    await _act(() async {
      for (final src in d.paths) {
        if (remote) {
          // computer -> device
          await _uploadTree(c, src, path);
        } else {
          // device -> computer
          await _downloadTree(c, src, path);
        }
        n++;
      }
    });
    if (mounted && n > 0) snack(context, 'Copied $n to ${remote ? c.peer.name : 'this computer'}', icon: Icons.done_rounded);
  }

  Future<void> _uploadTree(PeerConn c, String local, String remoteDir) async {
    final name = p.basename(local);
    final dest = remoteDir.isEmpty ? name : '$remoteDir/$name';
    if (FileSystemEntity.isDirectorySync(local)) {
      await c.post('/v1/fs/op', {'op': 'mkdir', 'path': dest});
      await for (final e in Directory(local).list(followLinks: false)) {
        await _uploadTree(c, e.path, dest);
      }
    } else {
      await c.upload(local, dest);
    }
  }

  Future<void> _downloadTree(PeerConn c, String rel, String localDir) async {
    final name = rel.split('/').last;
    final list = await c.get('/v1/fs/list', {'path': rel}).then<Map?>((v) => v as Map).catchError((_) => null);
    if (list != null && list['items'] is List && (await _isRemoteDir(c, rel))) {
      final dir = await freeName(p.join(localDir, name));
      await Directory(dir).create(recursive: true);
      for (final i in List<Map>.from(list['items'])) {
        await _downloadTree(c, '$rel/${i['name']}', dir);
      }
    } else {
      await c.download('/v1/fs/read', {'path': rel}, p.join(localDir, name));
    }
  }

  Future<bool> _isRemoteDir(PeerConn c, String rel) async {
    final parent = rel.contains('/') ? rel.substring(0, rel.lastIndexOf('/')) : '';
    final r = await c.get('/v1/fs/list', {'path': parent}) as Map;
    return List<Map>.from(r['items']).any((i) => i['name'] == rel.split('/').last && i['dir'] == true);
  }

  Future<void> sendSelectedToOther() async {
    final o = widget.other.currentState;
    if (o == null) return;
    await o.receive(DragFiles(remote, sel.map(_abs).toList()));
  }

  Future<void> moveOnDevice(List<String> names) async {
    final ctl = TextEditingController(text: path);
    final to = await askText(context, 'Move ${names.length} to folder', initial: ctl.text, label: 'Folder on ${title}', yes: 'Move');
    if (to == null) return;
    await _act(() async {
      if (remote) {
        await widget.conn!.post('/v1/fs/op', {'op': 'move', 'paths': names.map(_abs).toList(), 'to': to.trim()});
      } else {
        for (final n in names) {
          await File(_abs(n)).rename(await freeName(p.join(to.trim(), n)));
        }
      }
    });
  }

  void menu(Entry e) {
    final names = sel.contains(e.name) ? sel.toList() : [e.name];
    final ext = p.extension(e.name).toLowerCase();
    showSheet(context, (s) {
      void go(VoidCallback f) {
        Navigator.of(s).pop();
        f();
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetTitle(names.length == 1 ? e.name : '${names.length} items'),
          if (names.length == 1) Tile(icon: Icons.open_in_new_rounded, title: e.dir ? 'Open folder' : 'Open', onTap: () => go(() => open(e))),
          if (names.length == 1 && !e.dir && _textExt.contains(ext) && e.size < 2 << 20) Tile(icon: Icons.edit_note_rounded, title: 'Edit here', onTap: () => go(() => editText(e))),
          if (isDesktop && widget.other.currentState != null)
            Tile(
              icon: remote ? Icons.download_rounded : Icons.upload_rounded,
              title: remote ? 'Copy to this computer' : 'Copy to ${widget.other.currentState!.title}',
              onTap: () => go(() {
                setState(
                  () => sel
                    ..clear()
                    ..addAll(names),
                );
                sendSelectedToOther();
              }),
            ),
          Tile(icon: Icons.drive_file_move_rounded, title: 'Move to…', onTap: () => go(() => moveOnDevice(names))),
          if (names.length == 1) Tile(icon: Icons.drive_file_rename_outline_rounded, title: 'Rename', onTap: () => go(() => rename(e))),
          Tile(icon: Icons.delete_rounded, title: 'Delete', onTap: () => go(() => delete(names))),
        ],
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    if (remote) {
      final c = widget.conn!;
      if (_for != c.peer.id) {
        _for = c.peer.id;
        path = '';
        if (c.online) afterBuild(load);
      }
      if (!c.online)
        return Box(
          child: Empty(
            icon: Icons.cloud_off_rounded,
            title: '${c.peer.name} is offline',
            actions: [Btn('Reconnect', onTap: c.poke)],
          ),
        );
    } else if (_for == null) {
      _for = 'local';
      afterBuild(load);
    }
    final shown = q.isEmpty ? items : items.where((e) => e.name.toLowerCase().contains(q.toLowerCase())).toList();
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 4),
      child: Row(
        children: [
          Icon(remote ? deviceIcon(widget.conn!.peer.kind) : Icons.computer_rounded, color: pal.p2, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.w600, color: pal.ink),
            ),
          ),
          if (free > 0) Mut('${sizeText(free)} free', size: 12),
          IconBtn(Icons.create_new_folder_rounded, tip: 'New folder', onTap: newFolder),
          IconBtn(
            hidden ? Icons.visibility_rounded : Icons.visibility_off_rounded,
            tip: hidden ? 'Hide hidden files' : 'Show hidden files',
            onTap: () {
              hidden = !hidden;
              load();
            },
          ),
          IconBtn(Icons.refresh_rounded, tip: 'Refresh', onTap: load),
        ],
      ),
    );
    final crumbRow = SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        children: [
          IconBtn(Icons.arrow_upward_rounded, tip: 'Up', onTap: up),
          TextButton(
            onPressed: () => load(
              remote
                  ? ''
                  : p.rootPrefix(path).isEmpty
                  ? '/'
                  : p.rootPrefix(path),
            ),
            child: Text(remote ? 'Storage' : (p.rootPrefix(path).isEmpty ? '/' : p.rootPrefix(path))),
          ),
          for (var i = (remote ? 0 : 1); i < crumbs.length; i++) ...[
            Icon(Icons.chevron_right_rounded, size: 18, color: pal.mut),
            TextButton(onPressed: () => load(remote ? crumbs.take(i + 1).join('/') : p.joinAll(crumbs.take(i + 1))), child: Text(crumbs[i])),
          ],
        ],
      ),
    );
    final selBar = sel.isEmpty
        ? Padding(
            padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
            child: SearchField(hint: 'Filter this folder', maxWidth: 2000, onChanged: (v) => setState(() => q = v)),
          )
        : Padding(
            padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                IconBtn(Icons.close_rounded, tip: 'Clear selection', onTap: () => setState(sel.clear)),
                Text(
                  '${sel.length} selected',
                  style: TextStyle(color: pal.ink, fontWeight: FontWeight.w600),
                ),
                if (isDesktop && widget.other.currentState != null)
                  Btn(
                    remote ? 'Copy to computer' : 'Copy to ${widget.other.currentState!.title}',
                    small: true,
                    icon: remote ? Icons.download_rounded : Icons.upload_rounded,
                    onTap: sendSelectedToOther,
                  ),
                Btn('Move', small: true, onTap: () => moveOnDevice(sel.toList())),
                Btn('Delete', small: true, kind: BtnKind.danger, onTap: () => delete(sel.toList())),
              ],
            ),
          );
    Widget row(Entry e) {
      final on = sel.contains(e.name);
      final ext = p.extension(e.name).toLowerCase();
      final icon = e.dir
          ? Icons.folder_rounded
          : switch (kindOf(e.name)) {
              FileKind.image => Icons.image_rounded,
              FileKind.video => Icons.movie_rounded,
              FileKind.audio => Icons.audio_file_rounded,
              _ =>
                ext == '.pdf'
                    ? Icons.picture_as_pdf_rounded
                    : _textExt.contains(ext)
                    ? Icons.description_rounded
                    : Icons.insert_drive_file_rounded,
            };
      final color = e.dir
          ? const Color(0xFFFFCA28)
          : ext == '.pdf'
          ? const Color(0xFFFF5A4F)
          : pal.mut;
      final tile = Tile(
        lead: Icon(icon, color: color),
        title: e.name,
        sub: e.dir ? dayText(e.mtime) : '${sizeText(e.size)} · ${dayText(e.mtime)}',
        selected: on,
        onTap: () {
          if (sel.isNotEmpty) {
            setState(() => on ? sel.remove(e.name) : sel.add(e.name));
          } else {
            open(e);
          }
        },
        onLongPress: () => setState(() => on ? sel.remove(e.name) : sel.add(e.name)),
        trailing: IconBtn(Icons.more_vert_rounded, tip: 'More', onTap: () => menu(e)),
      );
      final names = on ? sel.toList() : [e.name];
      return GestureDetector(
        onSecondaryTap: () => menu(e),
        child: isDesktop
            ? Draggable<DragFiles>(
                data: DragFiles(remote, names.map(_abs).toList()),
                feedback: Material(
                  color: pal.p,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text(names.length == 1 ? e.name : '${names.length} items', style: TextStyle(color: pal.onP)),
                  ),
                ),
                childWhenDragging: Opacity(opacity: .5, child: tile),
                child: tile,
              )
            : tile,
      );
    }

    Widget body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        crumbRow,
        selBar,
        Expanded(
          child: error != null
              ? Empty(
                  icon: error!.contains('doesn’t share') ? Icons.lock_rounded : Icons.error_outline_rounded,
                  title: error!.contains('doesn’t share') ? 'Files aren’t shared' : 'Couldn’t open this folder',
                  text: error,
                  actions: [Btn('Try again', onTap: load)],
                )
              : loading && items.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : shown.isEmpty
              ? Empty(icon: Icons.folder_open_rounded, title: q.isEmpty ? 'Empty folder' : 'Nothing matches', text: isDesktop ? 'Drop files here to copy them.' : null)
              : ListView.builder(key: PageStorageKey('files-$remote'), padding: const EdgeInsets.fromLTRB(4, 0, 4, 12), itemCount: shown.length, itemBuilder: (c, i) => row(shown[i])),
        ),
      ],
    );
    // Drops from the other pane, and (on the device side) from the computer's own file manager.
    final content = body;
    body = DragTarget<DragFiles>(
      onWillAcceptWithDetails: (d) => d.data.fromDevice != remote,
      onAcceptWithDetails: (d) => receive(d.data),
      builder: (c, cand, _) => Stack(
        children: [
          Positioned.fill(child: content),
          if (cand.isNotEmpty || dropping)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: pal.p, width: 3),
                    color: pal.p.withValues(alpha: .08),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    if (isDesktop && remote) {
      body = DropTarget(
        onDragEntered: (_) => setState(() => dropping = true),
        onDragExited: (_) => setState(() => dropping = false),
        onDragDone: (d) {
          setState(() => dropping = false);
          receive(DragFiles(false, d.files.map((f) => f.path).toList()));
        },
        child: body,
      );
    }
    return Container(
      decoration: BoxDecoration(color: pal.s1, borderRadius: BorderRadius.circular(20)),
      clipBehavior: Clip.antiAlias,
      child: body,
    );
  }
}

String jsonPretty(Object o) => const JsonEncoder.withIndent('  ').convert(o);
