import 'package:material_ui/material_ui.dart';

import '../app/gatto_colors.dart';
import '../features/gatto/gatto_mood.dart';

/// The 3D Gatto render: a cut-out with a transparent background, cropped
/// at the left and bottom edges, so it is always anchored bottom-left.
const gattoArt = 'assets/gatto/gatto.png';

/// Gatto's portrait in a circle, for bubbles, rows and small moments.
class GattoPortrait extends StatelessWidget {
  const GattoPortrait({super.key, this.size = 56, this.ring = false});

  final double size;

  /// A giallo ring, for the moments Gatto is the speaker.
  final bool ring;

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    return Semantics(
      label: 'Gatto',
      image: true,
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(ring ? size * 0.045 : 0),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: ring ? c.accent : c.stage,
        ),
        child: ClipOval(
          child: ExcludeSemantics(
            child: ColoredBox(
              color: c.stage,
              child: Transform.scale(
                // Zoom in on the face.
                scale: 1.25,
                alignment: const Alignment(-0.1, 0.1),
                child: Image.asset(
                  gattoArt,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The obsidian stage: Gatto (or another character's scene) fills it and
/// the interface is laid over it. This is the signature of the app: the
/// character is the screen, not an ornament on it.
class GattoStage extends StatefulWidget {
  const GattoStage({
    super.key,
    this.mood = GattoMood.idle,
    this.art = gattoArt,
    this.artAlignment = Alignment.bottomCenter,
    this.artFit = BoxFit.contain,
    this.roundBottom = true,
    this.scrim = true,
    this.child,
  });

  /// Gatto breathes when idle and leans in when listening or talking.
  final GattoMood mood;

  /// The image that fills the stage.
  final String art;
  final Alignment artAlignment;

  /// Contain for the Gatto cut-out; cover for a full scene.
  final BoxFit artFit;
  final bool roundBottom;

  /// Darkens the bottom so text laid over the art stays readable.
  final bool scrim;

  /// Laid over the art.
  final Widget? child;

  @override
  State<GattoStage> createState() => _GattoStageState();
}

class _GattoStageState extends State<GattoStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
  );

  @override
  void initState() {
    super.initState();
    if (GattoMotion.loops) _breath.repeat(reverse: true);
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    final lean = switch (widget.mood) {
      GattoMood.listening => 1.06,
      GattoMood.talking => 1.04,
      GattoMood.happy => 1.08,
      _ => 1.0,
    };
    return ClipRRect(
      borderRadius: BorderRadius.vertical(
        bottom: Radius.circular(widget.roundBottom ? GattoRadius.stage : 0),
      ),
      child: ColoredBox(
        color: c.stage,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // A warm light behind Gatto, so the cut-out has depth.
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.25, 0.1),
                  radius: 0.85,
                  colors: [
                    c.accent.withValues(alpha: 0.15),
                    c.accent.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
            ExcludeSemantics(
              child: AnimatedScale(
                scale: lean,
                duration: GattoMotion.settle,
                curve: GattoMotion.spring,
                child: AnimatedBuilder(
                  animation: _breath,
                  builder: (context, child) => Transform.scale(
                    scale:
                        1 + 0.018 * Curves.easeInOut.transform(_breath.value),
                    alignment: Alignment.bottomCenter,
                    child: child,
                  ),
                  child: Image.asset(
                    widget.art,
                    fit: widget.artFit,
                    alignment: widget.artAlignment,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
            if (widget.scrim)
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.55, 1],
                    colors: [
                      c.stage.withValues(alpha: 0),
                      c.stage.withValues(alpha: 0.8),
                    ],
                  ),
                ),
              ),
            if (widget.child != null) widget.child!,
          ],
        ),
      ),
    );
  }
}
