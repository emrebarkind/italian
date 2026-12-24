import 'dart:async';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/gatto_colors.dart';

/// A visible countdown before the learner speaks: a giallo ring that
/// empties over [duration], with the seconds left in the middle.
class CountdownRing extends StatefulWidget {
  const CountdownRing({
    super.key,
    required this.duration,
    required this.onDone,
    this.size = 96,
  });

  final Duration duration;
  final VoidCallback onDone;
  final double size;

  @override
  State<CountdownRing> createState() => _CountdownRingState();
}

class _CountdownRingState extends State<CountdownRing>
    with SingleTickerProviderStateMixin {
  // The ring is drawn by the animation; the timer decides when it is over,
  // counted from when the ring appeared.
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..forward();
  late final Timer _done;

  @override
  void initState() {
    super.initState();
    _done = Timer(widget.duration, () => widget.onDone());
  }

  @override
  void dispose() {
    _done.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    return Semantics(
      label: 'Think first',
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final left = widget.duration * (1 - _c.value);
            final seconds = (left.inMilliseconds / 1000).ceil();
            return CustomPaint(
              painter: _RingPainter(
                progress: 1 - _c.value,
                track: c.surfaceMuted,
                color: c.accent,
              ),
              child: Center(
                child: Text(
                  '$seconds',
                  style: TextStyle(
                    fontFamily: gattoDisplayFont,
                    fontSize: widget.size * 0.36,
                    fontWeight: FontWeight.w800,
                    color: c.text,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.progress,
    required this.track,
    required this.color,
  });

  final double progress;
  final Color track;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 8.0;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawArc(rect, 0, math.pi * 2, false, base);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      base
        ..color = color
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color || old.track != track;
}

/// Hold to speak, let go when done (the onboarding scene's control).
class HoldToSpeakButton extends StatelessWidget {
  const HoldToSpeakButton({
    super.key,
    required this.listening,
    required this.checking,
    required this.onPress,
    required this.onRelease,
  });

  final bool listening;
  final bool checking;
  final VoidCallback onPress;
  final VoidCallback onRelease;

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    final bg = listening ? c.accent : c.action;
    final fg = listening ? c.onAccent : c.onAction;
    return Semantics(
      button: true,
      label: 'Hold to say it',
      child: GestureDetector(
        onTapDown: checking
            ? null
            : (_) {
                HapticFeedback.lightImpact();
                onPress();
              },
        onTapUp: checking ? null : (_) => onRelease(),
        onTapCancel: checking ? null : onRelease,
        child: AnimatedScale(
          scale: listening ? 0.97 : 1,
          duration: GattoMotion.quick,
          curve: GattoMotion.spring,
          child: Container(
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: checking ? c.surfaceMuted : bg,
              borderRadius: BorderRadius.circular(GattoRadius.control),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  listening ? CupertinoIcons.waveform : CupertinoIcons.mic_fill,
                  size: 20,
                  color: checking ? c.textMuted : fg,
                ),
                const SizedBox(width: 8),
                Text(
                  checking
                      ? 'Gatto is listening…'
                      : listening
                      ? 'Let go when you are done'
                      : 'Hold to say it',
                  style: TextStyle(
                    fontFamily: gattoDisplayFont,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: checking ? c.textMuted : fg,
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

/// The live loudness of the learner's voice while shadowing, as bars
/// (dBFS samples, newest on the right). Drawn only; nothing is kept.
class LoudnessEnvelope extends StatelessWidget {
  const LoudnessEnvelope({super.key, required this.samples, this.height = 48});

  final List<double> samples;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: CustomPaint(
      painter: _EnvelopePainter(samples, GattoColors.of(context).accent),
    ),
  );
}

class _EnvelopePainter extends CustomPainter {
  _EnvelopePainter(this.samples, this.color);

  final List<double> samples;
  final Color color;
  static const bars = 40;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeCap = StrokeCap.round;
    final gap = size.width / bars;
    paint.strokeWidth = gap * 0.55;
    final recent = samples.length > bars
        ? samples.sublist(samples.length - bars)
        : samples;
    final offset = bars - recent.length;
    for (var i = 0; i < recent.length; i++) {
      // -60 dBFS (silence) .. 0 dBFS (loud).
      final level = ((recent[i] + 60) / 60).clamp(0.06, 1.0);
      final h = size.height * level;
      final x = gap * (offset + i + 0.5);
      canvas.drawLine(
        Offset(x, (size.height - h) / 2),
        Offset(x, (size.height + h) / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_EnvelopePainter old) => true;
}
