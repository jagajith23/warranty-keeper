import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Anything tappable: it gives a little when pressed, and says what it is.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.label, this.selected, this.scale = .96});
  final Widget child;
  final VoidCallback? onTap;
  final String? label;
  final bool? selected;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: widget.label,
        selected: widget.selected,
        excludeSemantics: widget.label != null,
        onTap: widget.label != null ? widget.onTap : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: widget.onTap == null ? null : (_) => _set(true),
          onTapUp: (_) => _set(false),
          onTapCancel: () => _set(false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _down ? widget.scale : 1,
            duration: const Duration(milliseconds: 120),
            child: widget.child,
          ),
        ),
      );
}

/// A square outlined button holding one icon.
class TileButton extends StatelessWidget {
  const TileButton({super.key, required this.icon, required this.label, this.onTap, this.size = 44, this.filled = false});
  final Widget icon;
  final String label;
  final VoidCallback? onTap;
  final double size;
  final bool filled;

  @override
  Widget build(BuildContext context) => Pressable(
        label: label,
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            color: filled ? white : black,
            shape: squircle(rTile, side: filled ? null : line(.27)),
          ),
          child: IconTheme(data: IconThemeData(color: filled ? black : white, size: 20), child: icon),
        ),
      );
}

/// The wide button at the foot of a screen: white for the main thing, outlined otherwise.
class PillButton extends StatelessWidget {
  const PillButton({super.key, required this.label, this.onTap, this.primary = true});
  final String label;
  final VoidCallback? onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) => Pressable(
        label: label,
        onTap: onTap,
        scale: .97,
        child: Opacity(
          opacity: onTap == null ? .4 : 1,
          child: Container(
            height: 56,
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              color: primary ? white : black,
              shape: squircle(rPill, side: primary ? null : line(.28)),
            ),
            child: Text(label, style: body(15, weight: FontWeight.w700, color: primary ? black : white)),
          ),
        ),
      );
}

/// A small choice that fills white when picked.
class Chip2 extends StatelessWidget {
  const Chip2({super.key, required this.label, required this.on, required this.onTap, this.dashed = false, this.dot});
  final String label;
  final bool on;
  final VoidCallback onTap;
  final bool dashed;

  /// A small mark before the label.
  final Color? dot;

  @override
  Widget build(BuildContext context) => Pressable(
        label: dot == null ? label : '$label, ends soon',
        selected: on,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: ShapeDecoration(
            color: on ? white : black,
            shape: squircle(rChip, side: on ? white : line(dashed ? .18 : .28)),
          ),
          child: Center(
            widthFactor: 1,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (dot != null) ...[
                Container(width: 7, height: 7, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                const SizedBox(width: 7),
              ],
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 200),
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: body(13, weight: FontWeight.w700, color: on ? black : white)),
              ),
            ]),
          ),
        ),
      );
}

/// Back button, title and one quiet line under it.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({super.key, required this.title, this.subtitle, this.trailing});
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
        child: Row(children: [
          TileButton(
            label: 'Back',
            icon: const Icon(Icons.chevron_left_rounded, size: 26),
            onTap: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(
                header: true,
                child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: display(20, weight: 600, spacing: -.01)),
              ),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(13, color: grey)),
                ),
            ]),
          ),
          ?trailing,
        ]),
      );
}

/// A screen: header, scrolling middle, and buttons that stay at the foot.
class ScreenPage extends StatelessWidget {
  const ScreenPage({super.key, required this.header, required this.child, this.footer});
  final Widget header;
  final Widget child;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            header,
            Expanded(child: child),
            if (footer != null) Padding(padding: const EdgeInsets.fromLTRB(24, 10, 24, 18), child: footer),
          ]),
        ),
      );
}

/// An on and off switch, filled with the accent when on.
class Toggle extends StatelessWidget {
  const Toggle({super.key, required this.label, required this.on, this.onTap});
  final String label;
  final bool on;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        toggled: on,
        child: Pressable(
          label: label,
          onTap: onTap,
          child: SizedBox(
            width: 56,
            height: 44,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 56,
                height: 32,
                padding: const EdgeInsets.all(4),
                alignment: on ? Alignment.centerRight : Alignment.centerLeft,
                decoration: ShapeDecoration(
                  color: on ? Theme.of(context).colorScheme.primary : black,
                  shape: squircle(rChip, side: on ? Colors.transparent : line(.35)),
                ),
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: ShapeDecoration(color: on ? black : white, shape: squircle(rField)),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Asks before something is deleted for good. True means go ahead.
Future<bool> confirmDelete(BuildContext context, {required String title, required String message}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: black,
        shape: squircle(rPill + 6, side: line(.28)),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: display(20, weight: 600)),
            const SizedBox(height: 8),
            Text(message, style: body(14, color: grey, height: 1.45)),
            const SizedBox(height: 18),
            PillButton(label: 'Delete', onTap: () => Navigator.of(context).pop(true)),
            const SizedBox(height: 8),
            PillButton(label: 'Keep it', primary: false, onTap: () => Navigator.of(context).pop(false)),
          ]),
        ),
      ),
    ) ??
    false;
