import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';
import 'widgets.dart';

/// One step of a guide: a single instruction, what belongs to it, and one main button.
/// Linking, the PIN, "Connect away from home" and the connection pages all use it.
class StepPage extends StatelessWidget {
  final String bar, title;
  final String? text;
  final int step, of;
  final List<Widget> children;
  final Widget? main, alt;
  final VoidCallback? onBack;
  final bool wide;

  /// Titles and texts of the steps before and after: the heading takes as much room as the tallest
  /// of them, so what's below it stays exactly where it was.
  final List<(String, String?)> sameHeightAs;
  const StepPage({
    super.key,
    required this.bar,
    required this.title,
    this.text,
    this.step = 0,
    this.of = 0,
    this.children = const [],
    this.main,
    this.alt,
    this.onBack,
    this.wide = false,
    this.sameHeightAs = const [],
  });

  Widget _head(Pal pal, String title, String? text) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Semantics(
        header: true,
        child: Text(
          title,
          style: TextStyle(fontSize: 25, height: 1.2, fontWeight: FontWeight.w600, color: pal.ink),
        ),
      ),
      if (text != null) ...[const SizedBox(height: 8), Mut(text, size: 15.5)],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final pal = context.pal, max = wide ? 760.0 : 520.0;
    Widget column(Widget child) => Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: max),
        child: child,
      ),
    );
    return PopScope(
      canPop: onBack == null,
      onPopInvokedWithResult: (did, _) {
        if (!did) onBack?.call();
      },
      child: Scaffold(
        backgroundColor: pal.bg,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
                child: Row(
                  children: [
                    IconBtn(Icons.arrow_back_rounded, tip: 'Back', onTap: onBack ?? () => Navigator.of(context).maybePop()),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        bar,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: pal.ink),
                      ),
                    ),
                    if (of > 0) Mut('Step $step of $of'),
                  ],
                ),
              ),
              if (of > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: ExcludeSemantics(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(value: step / of, minHeight: 4, backgroundColor: pal.s2),
                    ),
                  ),
                ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                  child: column(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Stack(
                          children: [
                            for (final (t, x) in sameHeightAs) Visibility.maintain(visible: false, child: ExcludeSemantics(child: _head(pal, t, x))),
                            _head(pal, title, text),
                          ],
                        ),
                        const SizedBox(height: 16),
                        ...children,
                      ],
                    ),
                  ),
                ),
              ),
              if (main != null || alt != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                  child: column(
                    Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [?main, if (main != null && alt != null) const SizedBox(height: 6), ?alt]),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The last page of a guide.
class DonePage extends StatelessWidget {
  final String title, text;
  final List<Widget> children;
  final Widget main;
  final Widget? alt;
  const DonePage({super.key, required this.title, required this.text, this.children = const [], required this.main, this.alt});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Scaffold(
      backgroundColor: pal.bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.check_circle_rounded, size: 84, color: pal.ok),
                  const SizedBox(height: 14),
                  Semantics(
                    header: true,
                    liveRegion: true,
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 26, height: 1.2, fontWeight: FontWeight.w600, color: pal.ink),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    text,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: pal.mut, fontSize: 15.5, height: 1.4),
                  ),
                  const SizedBox(height: 18),
                  ...children,
                  const SizedBox(height: 18),
                  main,
                  if (alt != null) ...[const SizedBox(height: 6), alt!],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One of several choices; the recommended one says so.
class Pick extends StatelessWidget {
  final IconData icon;
  final String title, sub;
  final String? tag;
  final bool on;
  final VoidCallback onTap;
  const Pick({super.key, required this.icon, required this.title, required this.sub, this.tag, required this.on, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: on,
        child: Material(
          color: on ? mix(pal.p, pal.s1, .14) : pal.s1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(pal.r2),
            side: BorderSide(color: on ? pal.p : pal.line, width: on ? 2 : 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(icon, color: on ? pal.p2 : pal.mut),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              title,
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: pal.ink),
                            ),
                            if (tag != null)
                              Text(
                                tag!,
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: pal.p2),
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Mut(sub),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(on ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: on ? pal.p2 : pal.mut),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A value to use somewhere else, with its Copy button.
class CopyBox extends StatelessWidget {
  final String label, value;
  const CopyBox(this.label, this.value, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Box(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Mut(label),
                const SizedBox(height: 2),
                SelectableText(
                  value,
                  style: TextStyle(fontFamily: 'monospace', fontSize: 14, height: 1.4, color: context.pal.ink),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Btn(
            'Copy',
            small: true,
            icon: Icons.content_copy_rounded,
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: value));
              if (context.mounted) snack(context, '$label copied');
            },
          ),
        ],
      ),
    ),
  );
}

/// A text box to type or paste a secret into: dots, an eye button and Paste.
class SecretField extends StatefulWidget {
  final String label;
  final String? hint;
  final TextEditingController controller;
  final ValueChanged<String>? onSubmitted, onChanged;
  final bool hidden, autofocus, paste;
  const SecretField({super.key, required this.label, required this.controller, this.hint, this.onSubmitted, this.onChanged, this.hidden = true, this.autofocus = false, this.paste = true});
  @override
  State<SecretField> createState() => _SecretFieldState();
}

class _SecretFieldState extends State<SecretField> {
  bool show = false;
  @override
  Widget build(BuildContext context) {
    final pal = context.pal, hide = widget.hidden && !show;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(
            widget.label,
            style: TextStyle(fontWeight: FontWeight.w600, color: pal.ink, fontSize: 14),
          ),
        ),
        TextField(
          controller: widget.controller,
          obscureText: hide,
          autocorrect: false,
          enableSuggestions: false,
          autofocus: widget.autofocus,
          onSubmitted: widget.onSubmitted,
          onChanged: widget.onChanged,
          style: TextStyle(color: pal.ink, fontSize: 16),
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: TextStyle(color: pal.mut),
            filled: true,
            fillColor: pal.s2,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.hidden) IconBtn(show ? Icons.visibility_off_rounded : Icons.visibility_rounded, tip: show ? 'Hide it' : 'Show it', onTap: () => setState(() => show = !show)),
                if (widget.paste)
                  IconBtn(
                    Icons.content_paste_rounded,
                    tip: 'Paste',
                    onTap: () async {
                      final t = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim();
                      if (t == null || t.isEmpty) return;
                      widget.controller.text = t;
                      widget.onChanged?.call(t);
                    },
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// "More options", closed until it's needed.
class More extends StatelessWidget {
  final String label;
  final bool open;
  final List<Widget> children;
  const More({super.key, this.label = 'More options', this.open = false, required this.children});
  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
    child: Material(
      type: MaterialType.transparency,
      child: ExpansionTile(
        initiallyExpanded: open,
        tilePadding: const EdgeInsets.symmetric(horizontal: 4),
        childrenPadding: const EdgeInsets.only(bottom: 6),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        title: Text(
          label,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: context.pal.p2),
        ),
        children: children,
      ),
    ),
  );
}

/// A line that says something is being worked on.
class Working extends StatelessWidget {
  final String text;
  const Working(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)),
          const SizedBox(width: 12),
          Expanded(child: Mut(text, size: 15)),
        ],
      ),
    ),
  );
}
