import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../app/region_palette.dart';
import '../../ui/gatto_stage.dart';

/// Gatto drawn in code: shown by [GattoAvatar] when no Rive file or PNG
/// for the mood is bundled. Always brand yellow, whatever the region theme.
class GattoPlaceholder extends StatelessWidget {
  const GattoPlaceholder({super.key, this.size = 36});

  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Gatto',
    child: ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        // The 3D render; the code-drawn face only if the art fails to load.
        child: ClipOval(
          child: ColoredBox(
            color: GattoColors.obsidian,
            child: Image.asset(
              gattoArt,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const CustomPaint(
                painter: GattoFacePainter(
                  fur: AppColors.gattoYellow,
                  ink: AppColors.onGattoYellow,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A round yellow cat face with ears, eyes, nose and whiskers.
class GattoFacePainter extends CustomPainter {
  const GattoFacePainter({required this.fur, required this.ink});

  final Color fur;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final c = size.center(Offset.zero);
    Offset at(double dx, double dy) => c + Offset(dx * s, dy * s);

    final furPaint = Paint()..color = fur;
    final inkFill = Paint()..color = ink;
    final inkLine = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.03
      ..strokeCap = StrokeCap.round;

    // Ears, then the head on top so the ears look attached.
    for (final side in const [-1.0, 1.0]) {
      final ear = Path()
        ..moveTo(at(side * 0.40, -0.12).dx, at(side * 0.40, -0.12).dy)
        ..lineTo(at(side * 0.34, -0.50).dx, at(side * 0.34, -0.50).dy)
        ..lineTo(at(side * 0.08, -0.32).dx, at(side * 0.08, -0.32).dy)
        ..close();
      canvas.drawPath(ear, furPaint);
    }
    canvas.drawCircle(at(0, 0.06), s * 0.40, furPaint);

    // Eyes and nose.
    for (final side in const [-1.0, 1.0]) {
      canvas.drawOval(
        Rect.fromCenter(
          center: at(side * 0.15, -0.01),
          width: s * 0.07,
          height: s * 0.11,
        ),
        inkFill,
      );
    }
    final nose = Path()
      ..moveTo(at(-0.045, 0.10).dx, at(-0.045, 0.10).dy)
      ..lineTo(at(0.045, 0.10).dx, at(0.045, 0.10).dy)
      ..lineTo(at(0, 0.15).dx, at(0, 0.15).dy)
      ..close();
    canvas.drawPath(nose, inkFill);

    // Whiskers.
    for (final side in const [-1.0, 1.0]) {
      canvas.drawLine(at(side * 0.12, 0.15), at(side * 0.42, 0.10), inkLine);
      canvas.drawLine(at(side * 0.12, 0.19), at(side * 0.42, 0.22), inkLine);
    }
  }

  @override
  bool shouldRepaint(GattoFacePainter old) => old.fur != fur || old.ink != ink;
}
