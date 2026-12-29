import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../core/engine.dart';
import '../core/pc_input.dart';
import '../mirror/pc_view.dart';
import 'theme.dart';
import 'widgets.dart';

/// The one computer this phone shows, and what the others said about their screens.
class PcUse extends ChangeNotifier {
  PcView? view;
  String? peer;

  /// What each computer allows: see, control, ask, locked (GET /v1/pc and its events).
  final Map<String, Map> says = {};

  /// Why the last try ended, for each computer, with its answer code.
  final Map<String, (String, int?)> ended = {};

  void onEvent(PeerConn c, Map e) {
    final id = c.peer.id;
    if (e.containsKey('see'))
      says[id] = {
        ...?says[id],
        for (final k in ['see', 'control', 'ask']) k: e[k],
      };
    if (peer == id) view?.onPc(e);
    notifyListeners();
  }

  Future<void> load(PeerConn c) async {
    try {
      says[c.peer.id] = await c.get('/v1/pc') as Map;
      notifyListeners();
    } catch (_) {} // offline, or an older FluidLink there
  }

  Future<void> start(PeerConn c, {PcView? with_}) async {
    await stop();
    ended.remove(c.peer.id);
    peer = c.peer.id;
    final v = view = with_ ?? PcView.to(c);
    v.addListener(_changed);
    notifyListeners();
    await v.start();
  }

  void _changed() {
    final v = view, id = peer;
    if (v != null && id != null && v.status == 'ended') {
      if (v.why != null) ended[id] = (v.why!, v.code);
      _clear();
    }
    notifyListeners();
  }

  void _clear() {
    view?.removeListener(_changed);
    view = null;
    peer = null;
  }

  Future<void> stop() async {
    final v = view;
    if (v == null) return;
    _clear();
    notifyListeners();
    await v.stop();
  }
}

final pcUse = PcUse();

/// On the phone, at the top of the Screen page: use the linked computer from here.
class UsePc extends StatefulWidget {
  final PeerConn conn;
  const UsePc(this.conn, {super.key});
  @override
  State<UsePc> createState() => _UsePcState();
}

class _UsePcState extends State<UsePc> {
  bool _was = false;
  Route<void>? _live;

  @override
  void initState() {
    super.initState();
    pcUse.addListener(_on);
    engine.addListener(_online);
    _online();
  }

  @override
  void didUpdateWidget(UsePc old) {
    super.didUpdateWidget(old);
    if (old.conn.peer.id != widget.conn.peer.id) {
      _was = false;
      _online();
    }
  }

  @override
  void dispose() {
    pcUse.removeListener(_on);
    engine.removeListener(_online);
    super.dispose();
  }

  void _online() {
    final on = widget.conn.online;
    if (on && !_was) unawaited(pcUse.load(widget.conn));
    _was = on;
  }

  void _on() {
    if (!mounted) return;
    final v = pcUse.view;
    if (v != null && v.status == 'live' && _live == null) {
      final r = _live = fade<void>(PcLive(view: v, name: widget.conn.peer.name));
      Navigator.of(context, rootNavigator: true).push(r).whenComplete(() => _live = null);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([engine, pcUse]),
    builder: (context, _) {
      final c = widget.conn, name = c.peer.name, id = c.peer.id;
      final v = pcUse.peer == id ? pcUse.view : null;
      final says = pcUse.says[id], end = pcUse.ended[id];
      void go() => unawaited(pcUse.start(c));
      if (!c.online) {
        return Empty(icon: Icons.desktop_windows_rounded, title: '$name is offline', text: 'Open FluidLink there and it connects by itself.');
      }
      if (!c.can('pcScreen')) {
        return Empty(icon: Icons.desktop_windows_rounded, title: '$name can’t show its screen yet', text: 'Update FluidLink there first. It works on Linux and Windows.');
      }
      if (v != null) {
        return Empty(
          icon: Icons.desktop_windows_rounded,
          title: says?['ask'] == false && !v.desktopAsks ? 'Connecting to $name' : 'Allow it on $name',
          text: v.desktopAsks
              ? 'The PC’s desktop asks once more. After that it remembers.'
              : says?['ask'] == false
              ? null
              : 'A question is showing on its screen.',
          actions: [Btn('Cancel', onTap: () => unawaited(pcUse.stop()))],
        );
      }
      if (says?['see'] == false) {
        return Empty(icon: Icons.visibility_off_rounded, title: '$name doesn’t show its screen', text: 'It’s turned off there. Turn it on in FluidLink on the PC, under Screen.');
      }
      if (end != null && (end.$2 == 423 || end.$1 == 'The computer locked')) {
        return Empty(
          icon: Icons.lock_rounded,
          title: '$name is locked',
          text: 'Unlock it at the PC first, then try again.',
          actions: [Btn.p('Try again', onTap: go)],
        );
      }
      return Empty(
        icon: Icons.desktop_windows_rounded,
        title: end?.$1 ?? 'Use $name from here',
        text: says?['ask'] == false ? 'It opens right away, also when nobody is at the PC.' : 'Someone at the PC allows it. Choose “Always allow” there to connect when nobody is around.',
        actions: [Btn.p(end == null ? 'Show the PC' : 'Try again', icon: Icons.desktop_windows_rounded, onTap: go)],
      );
    },
  );
}

/// The computer's screen on the phone, with a trackpad, keys and buttons.
class PcLive extends StatefulWidget {
  final PcView view;
  final String name;
  const PcLive({super.key, required this.view, required this.name});
  @override
  State<PcLive> createState() => _PcLiveState();
}

class _PcLiveState extends State<PcLive> with WidgetsBindingObserver {
  PcView get v => widget.view;
  bool keys = false, turned = false;
  double zoom = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    v.addListener(_on);
    // An older message would cover the buttons.
    afterBuild(
      () => messengerKey.currentState
        ?..clearSnackBars()
        ..removeCurrentSnackBar(),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    v.removeListener(_on);
    if (turned) _orient(false);
    super.dispose();
  }

  void _on() {
    if (!mounted) return;
    if (v.status == 'ended') {
      final r = ModalRoute.of(context);
      if (r != null && r.isActive) Navigator.of(context).removeRoute(r);
      return;
    }
    setState(() {
      if (!v.control) keys = false;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) v.pause(false);
    if (s == AppLifecycleState.hidden || s == AppLifecycleState.paused) v.pause(true);
  }

  void _orient(bool land) {
    unawaited(SystemChrome.setPreferredOrientations(land ? [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight] : const []));
    unawaited(land ? SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky) : SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  }

  void _turn() {
    setState(() {
      turned = !turned;
      keys = false;
    });
    _orient(turned);
  }

  void _stop() => unawaited(pcUse.view == v ? pcUse.stop().then((_) => _on()) : v.stop());

  Widget _tools(bool side) {
    final items = [
      if (v.control && !side) _Tool(Icons.keyboard_rounded, 'Keys', on: keys, onTap: () => setState(() => keys = !keys)),
      _Tool(Icons.zoom_in_rounded, 'Zoom', on: zoom > 1, onTap: () => setState(() => zoom = zoom > 1 ? 1 : 2)),
      if (v.screens > 1) _Tool(Icons.monitor_rounded, 'Screen ${v.screen + 1}', onTap: () => v.pick((v.screen + 1) % v.screens)),
      _Tool(Icons.screen_rotation_rounded, turned ? 'Upright' : 'Turn', onTap: _turn),
      _Tool(Icons.close_rounded, 'Stop', danger: true, onTap: _stop),
    ];
    return side
        ? SizedBox(
            width: 72,
            child: Center(
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: items),
              ),
            ),
          )
        : Row(children: [for (final i in items) Expanded(child: i)]);
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final picture = _Picture(view: v, zoom: zoom);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (did) return;
        keys ? setState(() => keys = false) : _stop();
      },
      child: Scaffold(
        backgroundColor: pal.bg,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final side = turned || (box.maxHeight < 480 && box.maxWidth > box.maxHeight);
              if (side) {
                return Row(
                  children: [
                    Expanded(child: Center(child: picture)),
                    _tools(true),
                  ],
                );
              }
              return Column(
                children: [
                  Row(
                    children: [
                      IconBtn(Icons.arrow_back_rounded, tip: 'Back and stop', onTap: _stop),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          widget.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: pal.ink),
                        ),
                      ),
                    ],
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: box.maxHeight * .6),
                    child: picture,
                  ),
                  if (!v.control)
                    Expanded(
                      child: Empty(icon: Icons.visibility_rounded, title: 'Look only', text: 'Control is turned off on ${widget.name}.'),
                    )
                  else if (keys) ...[
                    _Keys(v),
                    const Spacer(),
                  ] else ...[
                    Expanded(
                      child: Padding(padding: const EdgeInsets.fromLTRB(10, 10, 10, 0), child: Trackpad(v)),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
                      child: Row(
                        children: [
                          Expanded(child: _Hold('Left', PcButton.left, v)),
                          const SizedBox(width: 8),
                          Expanded(child: _Hold('Right', PcButton.right, v)),
                        ],
                      ),
                    ),
                  ],
                  _tools(false),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Tool extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool on, danger;
  final VoidCallback onTap;
  const _Tool(this.icon, this.label, {this.on = false, this.danger = false, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final c = danger
        ? pal.err
        : on
        ? pal.p2
        : pal.ink;
    return Semantics(
      button: true,
      toggled: on ? true : null,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: c),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: c),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A mouse button that stays down for as long as the finger does, so the other hand can drag.
class _Hold extends StatefulWidget {
  final String label;
  final int button;
  final PcView view;
  const _Hold(this.label, this.button, this.view);
  @override
  State<_Hold> createState() => _HoldState();
}

class _HoldState extends State<_Hold> {
  bool down = false;
  void _set(bool on) {
    if (on == down) return;
    setState(() => down = on);
    widget.view.press(widget.button, on);
  }

  @override
  void dispose() {
    if (down) widget.view.press(widget.button, false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Semantics(
      button: true,
      label: '${widget.label} mouse button',
      onTap: () => widget.view.click(widget.button),
      excludeSemantics: true,
      child: Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: Container(
          height: 50,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: down ? pal.p2.withValues(alpha: .3) : pal.s2, borderRadius: BorderRadius.circular(14)),
          child: Text(
            widget.label,
            style: TextStyle(fontWeight: FontWeight.w600, color: pal.ink),
          ),
        ),
      ),
    );
  }
}

/// The picture. A tap clicks right there, a long press is the right button, and dragging scrolls
/// (or moves around while it's zoomed in).
class _Picture extends StatelessWidget {
  final PcView view;
  final double zoom;
  const _Picture({required this.view, required this.zoom});

  @override
  Widget build(BuildContext context) {
    final v = view;
    if (v.w == 0 || v.h == 0) return const SizedBox();
    return AspectRatio(
      aspectRatio: v.w / v.h,
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth, h = box.maxHeight;
          // Zoomed in, it follows the pointer.
          double at(double p, double size) => zoom == 1 ? 0 : min(0, max(size - size * zoom, size / 2 - p * size * zoom));
          final dx = at(v.pointer.dx, w), dy = at(v.pointer.dy, h);
          Offset there(Offset o) => Offset((o.dx - dx) / (w * zoom), (o.dy - dy) / (h * zoom));
          final id = v.player.texture;
          return Semantics(
            label: 'The computer’s screen',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: v.control
                  ? (d) => v
                      ..moveTo(there(d.localPosition))
                      ..click()
                  : null,
              onLongPressStart: v.control
                  ? (d) {
                      HapticFeedback.selectionClick();
                      v
                        ..moveTo(there(d.localPosition))
                        ..click(PcButton.right);
                    }
                  : null,
              onPanStart: v.control && zoom == 1 ? (d) => v.moveTo(there(d.localPosition)) : null,
              onPanUpdate: (d) {
                if (zoom > 1) {
                  v.moveTo(v.pointer - Offset(d.delta.dx / (w * zoom), d.delta.dy / (h * zoom)));
                } else if (v.control) {
                  v.scroll(d.delta);
                }
              },
              child: ClipRect(
                child: ColoredBox(
                  color: Colors.black,
                  child: Stack(
                    children: [
                      if (id != null)
                        Positioned(
                          left: dx,
                          top: dy,
                          width: w * zoom,
                          height: h * zoom,
                          child: Texture(textureId: id, filterQuality: FilterQuality.medium),
                        ),
                      if (v.broken || v.frames == 0)
                        Positioned.fill(
                          child: ColoredBox(
                            color: Colors.black54,
                            child: Center(
                              child: Text(v.broken ? 'Connecting again…' : 'Waiting for the first picture…', style: const TextStyle(color: Colors.white)),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Slide to move the pointer, tap to click, two fingers to scroll or (a tap) right-click.
class Trackpad extends StatefulWidget {
  final PcView view;
  const Trackpad(this.view, {super.key});
  @override
  State<Trackpad> createState() => _TrackpadState();
}

class _TrackpadState extends State<Trackpad> {
  final Map<int, Offset> _down = {};
  int _most = 0;
  double _moved = 0;
  Duration _since = Duration.zero;

  void _up(PointerEvent e, bool tap) {
    if (_down.remove(e.pointer) == null || _down.isNotEmpty) return;
    if (tap && _moved < 14 && e.timeStamp - _since < const Duration(milliseconds: 350)) {
      widget.view.click(_most > 1 ? PcButton.right : PcButton.left);
    }
    _most = 0;
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Trackpad',
    child: RawGestureDetector(
      // Keeps the page's own gestures (going back from the edge) out of the trackpad.
      gestures: {EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(EagerGestureRecognizer.new, (_) {})},
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (_down.isEmpty) {
            _moved = 0;
            _since = e.timeStamp;
          }
          _down[e.pointer] = e.localPosition;
          _most = max(_most, _down.length);
        },
        onPointerMove: (e) {
          if (!_down.containsKey(e.pointer)) return;
          _moved += e.localDelta.distance;
          if (_down.length > 1) {
            widget.view.scroll(e.localDelta / _down.length.toDouble());
          } else if (_most == 1) {
            widget.view.nudge(e.localDelta);
          }
        },
        onPointerUp: (e) => _up(e, true),
        onPointerCancel: (e) => _up(e, false),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: context.pal.s2, borderRadius: BorderRadius.circular(18)),
          child: const Mut('Slide here to move the pointer, tap to click. Or tap right on the picture.', size: 14, align: TextAlign.center, lines: 4),
        ),
      ),
    ),
  );
}

/// The keys a phone's keyboard doesn't have, and a field that keyboard types into. Nothing typed
/// stays there: each change goes to the computer.
class _Keys extends StatefulWidget {
  final PcView view;
  const _Keys(this.view);
  @override
  State<_Keys> createState() => _KeysState();
}

class _KeysState extends State<_Keys> {
  // Something to delete, or the phone's keyboard wouldn't report Backspace.
  static const _pad = '\u200b\u200b\u200b\u200b\u200b\u200b\u200b\u200b';
  final _c = TextEditingController(text: _pad);
  final _focus = FocusNode();
  String _was = _pad;

  @override
  void initState() {
    super.initState();
    _reset();
    afterBuild(() {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _reset() {
    _was = _pad;
    _c.value = const TextEditingValue(
      text: _pad,
      selection: TextSelection.collapsed(offset: _pad.length),
    );
  }

  void _typed(String now) {
    final (del, text) = typedChange(_was, now);
    _was = now;
    for (var i = 0; i < del; i++) {
      widget.view.key(PcKeys.backspace);
    }
    final t = text.replaceAll('\u200b', '');
    for (final (i, line) in t.split('\n').indexed) {
      if (i > 0) widget.view.key(PcKeys.enter);
      widget.view.type(line);
    }
    // Start over now and then, but never in the middle of a word being composed.
    if (now.length < 3 || (now.length > 300 && !_c.value.composing.isValid)) _reset();
  }

  Widget _key(String label, int sym, {IconData? icon, bool holds = false}) {
    final pal = context.pal;
    final on = holds && widget.view.held.contains(sym);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Semantics(
          button: true,
          toggled: holds ? on : null,
          label: label,
          excludeSemantics: true,
          child: Material(
            color: on ? pal.p2.withValues(alpha: .35) : pal.s2,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => holds ? widget.view.hold(sym) : widget.view.key(sym),
              child: SizedBox(
                height: 44,
                child: Center(
                  child: icon != null ? Icon(icon, size: 20, color: pal.ink) : Text(label, style: TextStyle(fontSize: 14, color: pal.ink)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(children: [_key('Esc', PcKeys.esc), _key('Tab', PcKeys.tab), _key('Ctrl', PcKeys.ctrl, holds: true), _key('Alt', PcKeys.alt, holds: true), _key('Win', PcKeys.win, holds: true)]),
        Row(
          children: [
            _key('Left', PcKeys.left, icon: Icons.arrow_back_rounded),
            _key('Up', PcKeys.up, icon: Icons.arrow_upward_rounded),
            _key('Down', PcKeys.down, icon: Icons.arrow_downward_rounded),
            _key('Right', PcKeys.right, icon: Icons.arrow_forward_rounded),
            Expanded(
              child: IconBtn(
                Icons.keyboard_rounded,
                tip: 'Show the keyboard',
                onTap: () {
                  _focus.requestFocus();
                  unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.show'));
                },
              ),
            ),
          ],
        ),
        SizedBox(
          height: 1,
          child: Opacity(
            opacity: 0,
            child: TextField(
              controller: _c,
              focusNode: _focus,
              autocorrect: false,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              textInputAction: TextInputAction.send,
              decoration: null,
              onChanged: _typed,
              onEditingComplete: () {}, // keep the keyboard open
              onSubmitted: (_) => widget.view.key(PcKeys.enter),
            ),
          ),
        ),
      ],
    ),
  );
}
