import 'package:material_ui/material_ui.dart';

import '../app/gatto_colors.dart';

enum GattoBubbleKind {
  /// What Gatto says: white on the stage, surface on the ground.
  gatto,

  /// What the learner says: cobalt.
  learner,
}

/// A speech bubble. Gatto's bubbles have their tail at the bottom left, the
/// learner's at the bottom right.
class GattoBubble extends StatelessWidget {
  const GattoBubble({
    super.key,
    required this.child,
    this.kind = GattoBubbleKind.gatto,
    this.onStage = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  });

  /// A bubble holding plain [text].
  factory GattoBubble.text(
    String text, {
    Key? key,
    Key? textKey,
    GattoBubbleKind kind = GattoBubbleKind.gatto,
    bool onStage = false,
    double fontSize = 17,
  }) => GattoBubble(
    key: key,
    kind: kind,
    onStage: onStage,
    child: _BubbleText(text, key: textKey, fontSize: fontSize),
  );

  final Widget child;
  final GattoBubbleKind kind;
  final bool onStage;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    final learner = kind == GattoBubbleKind.learner;
    final bg = learner
        ? c.action
        : onStage
        ? Colors.white
        : c.surface;
    final fg = learner
        ? c.onAction
        : onStage
        ? GattoColors.obsidian
        : c.text;
    const big = Radius.circular(22);
    const small = Radius.circular(6);
    return DefaultTextStyle.merge(
      style: TextStyle(color: fg),
      child: IconTheme.merge(
        data: IconThemeData(color: fg),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.only(
              topLeft: big,
              topRight: big,
              bottomLeft: learner ? big : small,
              bottomRight: learner ? small : big,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _BubbleText extends StatelessWidget {
  const _BubbleText(this.text, {super.key, required this.fontSize});

  final String text;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      fontSize: fontSize,
      height: 1.3,
      fontWeight: FontWeight.w500,
    ),
  );
}
