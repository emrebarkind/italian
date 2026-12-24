import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/gatto_colors.dart';

enum GattoButtonKind {
  /// Cobalt. The one primary action on a screen.
  action,

  /// Giallo. Celebration moments on the obsidian stage.
  accent,

  /// A quiet surface button for the second choice.
  quiet,

  /// Text only.
  ghost,
}

/// Gatto's button: 56 pt tall, rounded, and it gives a little under the
/// thumb (a spring scale and a haptic) so a tap feels physical.
class GattoButton extends StatefulWidget {
  const GattoButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailingIcon,
    this.kind = GattoButtonKind.action,
    this.expand = true,
    this.maxLines = 1,
  });

  final String label;

  /// Null disables the button.
  final VoidCallback? onPressed;
  final IconData? icon;
  final IconData? trailingIcon;
  final GattoButtonKind kind;

  /// Fills the available width.
  final bool expand;
  final int maxLines;

  @override
  State<GattoButton> createState() => _GattoButtonState();
}

class _GattoButtonState extends State<GattoButton> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    final enabled = widget.onPressed != null;
    final (Color bg, Color fg) = switch (widget.kind) {
      _ when !enabled && widget.kind != GattoButtonKind.ghost => (
        c.surfaceMuted,
        c.textMuted,
      ),
      GattoButtonKind.action => (c.action, c.onAction),
      GattoButtonKind.accent => (c.accent, c.onAccent),
      GattoButtonKind.quiet => (c.surface, c.text),
      GattoButtonKind.ghost => (
        Colors.transparent,
        enabled ? c.textMuted : c.textMuted.withValues(alpha: 0.5),
      ),
    };
    final ghost = widget.kind == GattoButtonKind.ghost;
    final content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.icon != null) ...[
          Icon(widget.icon, size: 20, color: fg),
          const SizedBox(width: 10),
        ],
        Flexible(
          child: Text(
            widget.label,
            maxLines: widget.maxLines,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: gattoDisplayFont,
              fontSize: 17,
              fontWeight: ghost ? FontWeight.w600 : FontWeight.w700,
              letterSpacing: -0.1,
              color: fg,
            ),
          ),
        ),
        if (widget.trailingIcon != null) ...[
          const SizedBox(width: 8),
          Icon(widget.trailingIcon, size: 20, color: fg),
        ],
      ],
    );
    return Semantics(
      button: true,
      enabled: enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _set(true) : null,
        onTapCancel: enabled ? () => _set(false) : null,
        onTapUp: enabled ? (_) => _set(false) : null,
        onTap: enabled
            ? () {
                HapticFeedback.selectionClick();
                widget.onPressed!();
              }
            : null,
        child: AnimatedScale(
          scale: _down ? 0.965 : 1,
          duration: _down
              ? const Duration(milliseconds: 80)
              : GattoMotion.settle,
          curve: _down ? Curves.easeOut : GattoMotion.spring,
          child: Container(
            constraints: BoxConstraints(minHeight: ghost ? 44 : 56),
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(GattoRadius.control),
            ),
            child: content,
          ),
        ),
      ),
    );
  }
}
