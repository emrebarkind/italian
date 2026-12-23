import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/region_palette.dart';
import 'gatto_mood.dart';

/// Gatto drawn in code, after the logo: a glossy yellow blob of a cat with
/// tall oval eyes, a tiny red nose and a curled tail. Shown by `GattoAvatar`
/// when no Rive file or PNG for the mood is bundled. Always brand yellow,
/// whatever the region theme.
class GattoPlaceholder extends StatelessWidget {
  const GattoPlaceholder({
    super.key,
    this.size = 36,
    this.mood = GattoMood.idle,
  });

  final double size;
  final GattoMood mood;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Gatto',
    child: ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: GattoFacePainter(
            fur: AppColors.gattoYellow,
            ink: AppColors.onGattoYellow,
            mood: mood,
          ),
        ),
      ),
    ),
  );
}

/// Paints Gatto. The face changes with [mood]: smiling eyes when happy, an
/// open mouth when talking, a tilted head when listening, a glance up when
/// thinking.
class GattoFacePainter extends CustomPainter {
  const GattoFacePainter({
    required this.fur,
    required this.ink,
    this.mood = GattoMood.idle,
  });

  final Color fur;
  final Color ink;
  final GattoMood mood;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final c = size.center(Offset.zero);
    Offset at(double dx, double dy) => c + Offset(dx * s, dy * s);

    final light = Color.lerp(fur, Colors.white, 0.45)!;
    final shade = Color.lerp(fur, AppColors.gattoYellowDeep, 0.85)!;

    final tilt = switch (mood) {
      GattoMood.listening => -0.10,
      GattoMood.thinking => 0.07,
      _ => 0.0,
    };

    // The tail lies on the ground behind the body and does not tilt.
    final tail = Path()
      ..moveTo(at(0.28, 0.26).dx, at(0.28, 0.26).dy)
      ..cubicTo(
        at(0.50, 0.26).dx,
        at(0.50, 0.26).dy,
        at(0.50, 0.42).dx,
        at(0.50, 0.42).dy,
        at(0.16, 0.41).dx,
        at(0.16, 0.41).dy,
      );
    canvas.drawPath(
      tail,
      Paint()
        ..color = shade
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.09
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      tail.shift(Offset(0, -s * 0.012)),
      Paint()
        ..color = fur
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.055
        ..strokeCap = StrokeCap.round,
    );

    canvas.save();
    canvas.translate(c.dx, c.dy + s * 0.2);
    canvas.rotate(tilt);
    canvas.translate(-c.dx, -(c.dy + s * 0.2));

    // One silhouette: two soft ears flowing into a pear-shaped body.
    final body = Path()..moveTo(at(0, -0.31).dx, at(0, -0.31).dy);
    void curve(List<double> p) => body.cubicTo(
      at(p[0], p[1]).dx,
      at(p[0], p[1]).dy,
      at(p[2], p[3]).dx,
      at(p[2], p[3]).dy,
      at(p[4], p[5]).dx,
      at(p[4], p[5]).dy,
    );
    curve([0.06, -0.31, 0.11, -0.31, 0.15, -0.34]); // flat top of the head
    curve([0.19, -0.38, 0.23, -0.44, 0.26, -0.47]); // up the right ear
    curve([0.29, -0.50, 0.32, -0.48, 0.325, -0.43]); // rounded tip
    curve([0.34, -0.26, 0.35, -0.16, 0.37, -0.06]); // down the cheek
    curve([0.46, 0.14, 0.44, 0.40, 0.0, 0.40]); // belly to the bottom
    curve([-0.44, 0.40, -0.46, 0.14, -0.37, -0.06]);
    curve([-0.35, -0.16, -0.34, -0.26, -0.325, -0.43]);
    curve([-0.32, -0.48, -0.29, -0.50, -0.26, -0.47]);
    curve([-0.23, -0.44, -0.19, -0.38, -0.15, -0.34]);
    curve([-0.11, -0.31, -0.06, -0.31, 0.0, -0.31]);
    body.close();

    final bounds = Rect.fromCircle(center: c, radius: s * 0.5);
    canvas.drawPath(
      body,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.25, -0.45),
          radius: 0.95,
          colors: [light, fur, shade],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(bounds),
    );

    // Gloss: two soft highlights, like light on glazed ceramic.
    final gloss = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.028
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      Path()
        ..moveTo(at(-0.27, -0.06).dx, at(-0.27, -0.06).dy)
        ..quadraticBezierTo(
          at(-0.27, -0.20).dx,
          at(-0.27, -0.20).dy,
          at(-0.24, -0.33).dx,
          at(-0.24, -0.33).dy,
        ),
      gloss,
    );
    canvas.drawPath(
      Path()
        ..moveTo(at(0.25, -0.12).dx, at(0.25, -0.12).dy)
        ..quadraticBezierTo(
          at(0.31, 0.02).dx,
          at(0.31, 0.02).dy,
          at(0.31, 0.14).dx,
          at(0.31, 0.14).dy,
        ),
      gloss,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: at(-0.08, -0.17),
        width: s * 0.10,
        height: s * 0.045,
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.45),
    );

    _face(canvas, s, at);
    canvas.restore();
  }

  void _face(Canvas canvas, double s, Offset Function(double, double) at) {
    final inkFill = Paint()..color = ink;
    final inkLine = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.03
      ..strokeCap = StrokeCap.round;
    final look = mood == GattoMood.thinking
        ? const Offset(0.02, -0.025)
        : Offset.zero;

    for (final side in const [-1.0, 1.0]) {
      final eye = at(side * 0.165 + look.dx, 0.03 + look.dy);
      if (mood == GattoMood.happy) {
        // Smiling eyes: two upward arcs.
        canvas.drawArc(
          Rect.fromCenter(center: eye, width: s * 0.11, height: s * 0.10),
          math.pi,
          math.pi,
          false,
          inkLine,
        );
        continue;
      }
      final big = mood == GattoMood.listening ? 1.12 : 1.0;
      canvas.drawOval(
        Rect.fromCenter(
          center: eye,
          width: s * 0.075 * big,
          height: s * 0.115 * big,
        ),
        inkFill,
      );
      canvas.drawCircle(
        eye + Offset(-s * 0.012, -s * 0.028),
        s * 0.012,
        Paint()..color = Colors.white.withValues(alpha: 0.85),
      );
    }

    canvas.drawOval(
      Rect.fromCenter(center: at(0, 0.115), width: s * 0.04, height: s * 0.026),
      Paint()..color = AppColors.gattoNose,
    );

    if (mood == GattoMood.talking) {
      canvas.drawOval(
        Rect.fromCenter(center: at(0, 0.18), width: s * 0.07, height: s * 0.06),
        inkFill,
      );
    } else if (mood == GattoMood.happy) {
      canvas.drawArc(
        Rect.fromCenter(
          center: at(0, 0.145),
          width: s * 0.12,
          height: s * 0.09,
        ),
        0.15 * math.pi,
        0.7 * math.pi,
        false,
        inkLine,
      );
    }
  }

  @override
  bool shouldRepaint(GattoFacePainter old) =>
      old.fur != fur || old.ink != ink || old.mood != mood;
}
