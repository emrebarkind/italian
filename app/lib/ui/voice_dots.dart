import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app/gatto_colors.dart';

enum VoiceState { idle, listening, speaking, thinking }

/// Gatto's voice: four dots. They rest when idle, ripple while Gatto
/// speaks, swell while Gatto listens and chase each other while Gatto
/// thinks.
class VoiceDots extends StatefulWidget {
  const VoiceDots({
    super.key,
    this.state = VoiceState.idle,
    this.size = 10,
    this.color,
  });

  final VoiceState state;

  /// Diameter of one dot at rest.
  final double size;
  final Color? color;

  @override
  State<VoiceDots> createState() => _VoiceDotsState();
}

class _VoiceDotsState extends State<VoiceDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  bool get _moving => widget.state != VoiceState.idle && GattoMotion.loops;

  @override
  void initState() {
    super.initState();
    if (_moving) _c.repeat();
  }

  @override
  void didUpdateWidget(VoiceDots old) {
    super.didUpdateWidget(old);
    if (_moving && !_c.isAnimating) {
      _c.repeat();
    } else if (!_moving && _c.isAnimating) {
      _c
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? GattoColors.of(context).accent;
    final s = widget.size;
    return Semantics(
      label: switch (widget.state) {
        VoiceState.idle => 'Gatto is ready',
        VoiceState.listening => 'Gatto is listening',
        VoiceState.speaking => 'Gatto is speaking',
        VoiceState.thinking => 'Gatto is thinking',
      },
      child: SizedBox(
        height: s * 3.2,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 4; i++)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: s * 0.35),
                  child: _dot(i, s, color),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dot(int i, double s, Color color) {
    final t = _c.value * 2 * math.pi;
    var h = s;
    var opacity = 1.0;
    switch (widget.state) {
      case VoiceState.idle:
        opacity = 0.9;
      case VoiceState.speaking:
        // A moving wave: each dot stretches into a bar in turn.
        h = s * (1 + 1.9 * (0.5 + 0.5 * math.sin(t - i * 0.9)));
      case VoiceState.listening:
        // All four breathe together, the outer two a little less.
        final amp = i == 1 || i == 2 ? 1.2 : 0.7;
        h = s * (1 + amp * (0.5 + 0.5 * math.sin(t)));
      case VoiceState.thinking:
        opacity = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(t - i * 1.2));
    }
    return Opacity(
      opacity: opacity,
      child: Container(
        width: s,
        height: h,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(s),
        ),
      ),
    );
  }
}
