import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'layout.dart';
import 'theme.dart';

// ------------------------------------------------------------------ logo and icons

class Logo extends StatelessWidget {
  final double size;
  const Logo({super.key, this.size = 40});
  @override
  // The rendered app icon itself, so the logo in the app always matches the one on your desktop
  // (the SVG's gradients and clip paths don't render the same in Flutter).
  Widget build(BuildContext context) => Image.asset('assets/icon.png', width: size, height: size, filterQuality: FilterQuality.medium, isAntiAlias: true);
}

IconData deviceIcon(String kind, [String os = '']) {
  switch (kind) {
    case 'phone':
      return Icons.smartphone_rounded;
    case 'tablet':
      return Icons.tablet_android_rounded;
    case 'tv':
      return Icons.tv_rounded;
  }
  if (os.contains('macOS')) return Icons.laptop_mac_rounded;
  if (os.contains('Windows')) return Icons.desktop_windows_rounded;
  return Icons.computer_rounded;
}

/// A rounded app-style tile with an icon, like the mockup's `.ico`.
class Ico extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final Widget? child;
  const Ico(this.icon, {super.key, required this.color, this.size = 52, this.child});
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(size * .3), boxShadow: const []),
    alignment: Alignment.center,
    clipBehavior: Clip.antiAlias,
    child: child ?? Icon(icon, color: Colors.white, size: size * .54),
  );
}

/// The FluidLink gradient tile.
class FlIco extends StatelessWidget {
  final double size;
  const FlIco({super.key, this.size = 30});
  @override
  Widget build(BuildContext context) => Logo(size: size);
}

class Dot extends StatelessWidget {
  final bool on;
  final Color? color;
  const Dot({super.key, this.on = true, this.color});
  @override
  Widget build(BuildContext context) => Container(
    width: 9,
    height: 9,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color ?? (on ? context.pal.ok : context.pal.mut)),
  );
}

// ------------------------------------------------------------------ surfaces

class Box extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Gradient? gradient;
  final VoidCallback? onTap;
  final double? radius;
  const Box({super.key, required this.child, this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 14), this.color, this.gradient, this.onTap, this.radius});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final r = BorderRadius.circular(radius ?? 20);
    final body = Padding(padding: padding, child: child);
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(color: gradient == null ? (color ?? pal.s1) : null, gradient: gradient, borderRadius: r),
        child: onTap == null ? body : InkWell(borderRadius: r, onTap: onTap, child: body),
      ),
    );
  }
}

class Sec extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const Sec(this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: context.pal.mut),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

class Mut extends StatelessWidget {
  final String text;
  final double size;
  final TextAlign? align;
  final int? lines;
  const Mut(this.text, {super.key, this.size = 13, this.align, this.lines});
  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: align,
    maxLines: lines,
    overflow: lines == null ? null : TextOverflow.ellipsis,
    style: TextStyle(color: context.pal.mut, fontSize: size, height: 1.35),
  );
}

// ------------------------------------------------------------------ buttons

enum BtnKind { normal, primary, text, danger }

class Btn extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final BtnKind kind;
  final bool small;
  final bool big;
  const Btn(this.label, {super.key, this.icon, this.onTap, this.kind = BtnKind.normal, this.small = false, this.big = false});
  const Btn.p(this.label, {super.key, this.icon, this.onTap, this.small = false, this.big = false}) : kind = BtnKind.primary;
  const Btn.t(this.label, {super.key, this.icon, this.onTap, this.small = false, this.big = false}) : kind = BtnKind.text;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final (bg, fg) = switch (kind) {
      BtnKind.primary => (pal.p, pal.onP),
      BtnKind.text => (Colors.transparent, pal.p2),
      BtnKind.danger => (mix(pal.err, pal.bg, .2), pal.err),
      BtnKind.normal => (pal.s2, pal.ink),
    };
    final h = small
        ? 34.0
        : big
        ? 52.0
        : 44.0;
    final disabled = onTap == null;
    return Opacity(
      opacity: disabled ? .45 : 1,
      child: Material(
        color: bg,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: h),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: small ? 12 : 18),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[Icon(icon, size: small ? 18 : 20, color: fg), const SizedBox(width: 8)],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: small ? 13.5 : 15),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class IconBtn extends StatelessWidget {
  final IconData icon;
  final String tip;
  final VoidCallback? onTap;
  final bool on;
  final int? badge;
  const IconBtn(this.icon, {super.key, required this.tip, this.onTap, this.on = false, this.badge});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Tooltip(
      message: tip,
      child: Material(
        color: on ? pal.pc : Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(icon, color: on ? pal.p2 : pal.ink, semanticLabel: tip),
                if (badge != null && badge! > 0)
                  Positioned(
                    top: 6,
                    right: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(color: pal.err, borderRadius: BorderRadius.circular(999)),
                      child: Text(
                        badge! > 99 ? '99+' : '$badge',
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                      ),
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

class Pill extends StatelessWidget {
  final String label;
  final bool on;
  final IconData? icon;
  final Widget? lead;
  final VoidCallback? onTap;
  const Pill(this.label, {super.key, this.on = false, this.icon, this.lead, this.onTap});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Material(
      color: on ? pal.pc : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: on ? Colors.transparent : pal.line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 34),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (lead != null) ...[lead!, const SizedBox(width: 6)],
                if (icon != null) ...[Icon(icon, size: 17, color: on ? pal.p2 : pal.ink), const SizedBox(width: 6)],
                Text(
                  label,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: on ? pal.p2 : pal.ink),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A list row: icon, title and subtitle, and something at the end.
class Tile extends StatelessWidget {
  final IconData? icon;
  final Widget? lead;
  final String title;
  final String? sub;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool selected;
  final int subLines;
  const Tile({super.key, this.icon, this.lead, required this.title, this.sub, this.trailing, this.onTap, this.onLongPress, this.selected = false, this.subLines = 1});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Material(
      color: selected ? pal.pc : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        onLongPress: onLongPress,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                if (lead != null) ...[lead!, const SizedBox(width: 12)] else if (icon != null) ...[Icon(icon, color: pal.ink), const SizedBox(width: 12)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w600, color: pal.ink, height: 1.3),
                      ),
                      if (sub != null && sub!.isNotEmpty)
                        Text(
                          sub!,
                          maxLines: subLines,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: pal.mut, fontSize: 13, height: 1.3),
                        ),
                    ],
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: 8), trailing!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SwitchTile extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String? sub;
  final bool value;
  final ValueChanged<bool>? onChanged;
  const SwitchTile({super.key, this.icon, required this.title, this.sub, required this.value, this.onChanged});
  @override
  Widget build(BuildContext context) => Tile(
    icon: icon,
    title: title,
    sub: sub,
    subLines: 3,
    onTap: onChanged == null ? null : () => onChanged!(!value),
    trailing: Switch(value: value, onChanged: onChanged),
  );
}

/// Big empty or error state, like the mockup's `.empty`.
class Empty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? text;
  final List<Widget> actions;
  const Empty({super.key, required this.icon, required this.title, this.text, this.actions = const []});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final short = context.shape.short;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: 20, vertical: short ? 12 : 40),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (context.shape.decorations) Icon(icon, size: 48, color: pal.p2),
              const SizedBox(height: 10),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600, color: pal.ink),
              ),
              if (text != null) ...[const SizedBox(height: 8), Mut(text!, size: 15, align: TextAlign.center)],
              if (actions.isNotEmpty) ...[const SizedBox(height: 14), Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: actions)],
            ],
          ),
        ),
      ),
    );
  }
}

class SearchField extends StatelessWidget {
  final String hint;
  final ValueChanged<String> onChanged;
  final TextEditingController? controller;
  final double maxWidth;
  const SearchField({super.key, required this.hint, required this.onChanged, this.controller, this.maxWidth = 320});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth, minHeight: 42),
      child: Container(
        decoration: BoxDecoration(color: pal.s2, borderRadius: BorderRadius.circular(999)),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: [
            Icon(Icons.search_rounded, color: pal.mut),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                style: TextStyle(color: pal.ink, fontSize: 16),
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: TextStyle(color: pal.mut),
                  border: InputBorder.none,
                  isDense: true,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class Field extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final bool mono;
  final TextInputType? keyboard;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final int maxLines;
  const Field({super.key, required this.label, required this.controller, this.hint, this.mono = false, this.keyboard, this.onSubmitted, this.autofocus = false, this.maxLines = 1});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(
            label,
            style: TextStyle(fontWeight: FontWeight.w600, color: pal.ink, fontSize: 14),
          ),
        ),
        TextField(
          controller: controller,
          autofocus: autofocus,
          keyboardType: keyboard,
          onSubmitted: onSubmitted,
          maxLines: maxLines,
          style: TextStyle(color: pal.ink, fontFamily: mono ? 'monospace' : null, fontSize: 16),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: pal.mut),
            filled: true,
            fillColor: pal.s2,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
        ),
      ],
    );
  }
}

class Note extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? tint;
  final Widget? action;
  const Note({super.key, required this.icon, required this.text, this.tint, this.action});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Box(
      color: mix(tint ?? pal.p, pal.s1, .14),
      child: Row(
        children: [
          Icon(icon, color: tint ?? pal.p2),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: TextStyle(color: pal.ink, height: 1.35)),
          ),
          if (action != null) ...[const SizedBox(width: 8), action!],
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ sheets and messages

/// A bottom sheet on phone-shaped windows, a centred card everywhere else.
Future<T?> showSheet<T>(BuildContext context, WidgetBuilder builder, {bool dismissible = true, double maxWidth = 480}) {
  final pal = context.pal;
  if (context.shape.bottomSheets) {
    return showModalBottomSheet<T>(
      context: context,
      isDismissible: dismissible,
      enableDrag: dismissible,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: pal.s1,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
        child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 20), child: builder(c)),
      ),
    );
  }
  return showDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    builder: (c) => Dialog(
      backgroundColor: pal.s1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SingleChildScrollView(padding: const EdgeInsets.all(22), child: builder(c)),
      ),
    ),
  );
}

class SheetTitle extends StatelessWidget {
  final String text;
  const SheetTitle(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: context.pal.ink, height: 1.2),
    ),
  );
}

void snack(BuildContext context, String text, {IconData? icon, String? action, VoidCallback? onAction}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m.hideCurrentSnackBar();
  m.showSnackBar(
    SnackBar(
      duration: Duration(seconds: action == null ? 4 : 7),
      content: Row(
        children: [
          if (icon != null) ...[Icon(icon, color: context.pal.bg, size: 20), const SizedBox(width: 10)],
          Expanded(child: Text(text)),
        ],
      ),
      action: action == null ? null : SnackBarAction(label: action, onPressed: onAction ?? () {}, textColor: context.pal.p),
    ),
  );
}

Future<bool> confirm(BuildContext context, String title, String text, {String yes = 'OK', bool danger = false}) async {
  final r = await showSheet<bool>(
    context,
    (c) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetTitle(title),
        Mut(text, size: 15),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            Btn.t('Cancel', onTap: () => Navigator.of(c).pop(false)),
            Btn(yes, kind: danger ? BtnKind.danger : BtnKind.primary, onTap: () => Navigator.of(c).pop(true)),
          ],
        ),
      ],
    ),
  );
  return r == true;
}

Future<String?> askText(BuildContext context, String title, {String initial = '', String label = 'Name', String yes = 'Save'}) async {
  final ctl = TextEditingController(text: initial);
  final r = await showSheet<String>(
    context,
    (c) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetTitle(title),
        Field(label: label, controller: ctl, autofocus: true, onSubmitted: (v) => Navigator.of(c).pop(v)),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          children: [
            Btn.t('Cancel', onTap: () => Navigator.of(c).pop()),
            Btn.p(yes, onTap: () => Navigator.of(c).pop(ctl.text)),
          ],
        ),
      ],
    ),
  );
  return r;
}

/// Keeps a page's content at a readable width on big windows.
class Readable extends StatelessWidget {
  final Widget child;
  final double? max;
  const Readable({super.key, required this.child, this.max});
  @override
  Widget build(BuildContext context) {
    final s = context.shape;
    final w = max ?? (s == WindowShape.veryWide ? Breakpoints.readableVeryWide : Breakpoints.readableWide);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: w),
        child: child,
      ),
    );
  }
}

/// Page padding that shrinks on short and narrow windows.
EdgeInsets pagePad(BuildContext context) {
  final s = context.shape;
  if (s == WindowShape.veryShort) return const EdgeInsets.fromLTRB(10, 6, 10, 10);
  if (s.short) return const EdgeInsets.fromLTRB(14, 8, 14, 14);
  if (s == WindowShape.narrowTall) return const EdgeInsets.fromLTRB(14, 6, 14, 18);
  return const EdgeInsets.fromLTRB(22, 8, 22, 24);
}

/// Runs [f] after the current frame, for work a build notices it needs (loading a page).
void afterBuild(FutureOr<void> Function() f) => WidgetsBinding.instance.addPostFrameCallback((_) => f());
