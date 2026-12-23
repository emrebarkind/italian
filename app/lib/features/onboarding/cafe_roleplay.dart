import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/region_palette.dart';
import 'onboarding_kit.dart';

/// One exchange at the bar: the barista speaks, the learner answers with
/// [phrase]. [options] (tap mode) holds [phrase] and two wrong answers.
@immutable
class CafeTurn {
  const CafeTurn({
    required this.barista,
    required this.baristaEn,
    required this.phrase,
    required this.phraseEn,
    required this.options,
  });

  final String barista;
  final String baristaEn;
  final String phrase;
  final String phraseEn;
  final List<String> options;
}

/// Rome day 2, "Al bar": order an espresso and a cornetto, then ask for the
/// bill (`tools/content/plans/rome.yaml`).
const cafeTurns = <CafeTurn>[
  CafeTurn(
    barista: 'Buongiorno! Cosa prende?',
    baristaEn: 'Good morning! What will you have?',
    phrase: 'Vorrei un caffè, per favore.',
    phraseEn: "I'd like a coffee, please.",
    options: [
      'Vorrei un caffè, per favore.',
      'Il conto, per favore.',
      'Buonanotte!',
    ],
  ),
  CafeTurn(
    barista: 'Ecco il caffè. Anche un cornetto?',
    baristaEn: 'Here is your coffee. A cornetto too?',
    phrase: 'Sì, un cornetto, grazie.',
    phraseEn: 'Yes, a cornetto, thanks.',
    options: ['Mi chiamo Sam.', 'Sì, un cornetto, grazie.', 'Buonanotte!'],
  ),
  CafeTurn(
    barista: 'Prego! Altro?',
    baristaEn: "You're welcome! Anything else?",
    phrase: 'Il conto, per favore.',
    phraseEn: 'The bill, please.',
    options: ['Buongiorno!', 'Mi chiamo Sam.', 'Il conto, per favore.'],
  ),
];

/// How the scene ended: the phrases the learner said, in order, and whether
/// the time ran out first.
@immutable
class CafeResult {
  const CafeResult({required this.phrases, required this.timedOut});
  final List<String> phrases;
  final bool timedOut;
}

/// A scripted, offline barista scene with a visible time limit. Voice mode:
/// the learner holds "Say it", says the hinted phrase out loud and lets go
/// (nothing is recorded or scored). Tap mode: pick the right phrase of three.
class CafeRoleplay extends StatefulWidget {
  const CafeRoleplay({
    super.key,
    required this.voice,
    required this.onFinished,
    this.intro,
    this.turns = cafeTurns,
    this.timeLimit = const Duration(seconds: 60),
  });

  final bool voice;
  final ValueChanged<CafeResult> onFinished;

  /// Optional scene-setting line shown above the conversation.
  final String? intro;
  final List<CafeTurn> turns;
  final Duration timeLimit;

  @override
  State<CafeRoleplay> createState() => _CafeRoleplayState();
}

class _CafeRoleplayState extends State<CafeRoleplay>
    with SingleTickerProviderStateMixin {
  final _said = <String>[];
  late final Timer _timer;
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  int _elapsed = 0;
  bool _holding = false;
  bool _wrong = false;
  bool _done = false;

  int get _limit => widget.timeLimit.inSeconds;
  CafeTurn get _turn => widget.turns[_said.length];

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _elapsed++);
      if (_elapsed >= _limit) _finish(timedOut: true);
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    _pulse.dispose();
    super.dispose();
  }

  /// The "Say it" button breathes only while held, so the screen is still
  /// at rest otherwise.
  void _setHolding(bool holding) {
    if (holding) {
      HapticFeedback.lightImpact();
      _pulse.repeat(reverse: true);
    } else {
      _pulse
        ..stop()
        ..reset();
    }
    setState(() => _holding = holding);
  }

  void _finish({required bool timedOut}) {
    if (_done) return;
    _done = true;
    _timer.cancel();
    widget.onFinished(CafeResult(phrases: List.of(_said), timedOut: timedOut));
  }

  void _complete() {
    if (_done) return;
    if (_holding) _setHolding(false);
    setState(() {
      _said.add(_turn.phrase);
      _wrong = false;
    });
    if (_said.length == widget.turns.length) _finish(timedOut: false);
  }

  void _pick(String option) {
    HapticFeedback.selectionClick();
    if (option == _turn.phrase) {
      _complete();
    } else {
      setState(() => _wrong = true);
    }
  }

  String get _clock {
    final left = (_limit - _elapsed).clamp(0, _limit);
    return '${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final finished = _said.length >= widget.turns.length;
    final low = _limit - _elapsed <= 10;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The scene header: where we are, the clock, the time left.
        Container(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
          color: AppColors.ink,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: AppColors.gattoYellow,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.local_cafe_outlined,
                      size: 22,
                      color: AppColors.onGattoYellow,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Bar in Rome',
                          style: text.titleLarge?.copyWith(
                            color: AppColors.paper,
                          ),
                        ),
                        Text(
                          '${(_said.length + 1).clamp(1, widget.turns.length)} / '
                          '${widget.turns.length}',
                          style: text.labelMedium?.copyWith(
                            color: AppColors.paper.withValues(alpha: 0.7),
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: low ? AppColors.terracotta : AppColors.paper,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _clock,
                      key: const ValueKey('cafe-timer'),
                      style: text.titleMedium?.copyWith(
                        color: low ? Colors.white : AppColors.ink,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: 1 - _elapsed / _limit,
                  minHeight: 4,
                  color: AppColors.gattoYellow,
                  backgroundColor: AppColors.paper.withValues(alpha: 0.2),
                ),
              ),
            ],
          ),
        ),
        if (widget.intro != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
            child: Text(
              widget.intro!,
              style: text.bodyMedium?.copyWith(
                color: AppColors.inkMuted,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            children: [
              for (
                var i = 0;
                i <= _said.length && i < widget.turns.length;
                i++
              ) ...[
                _Line(
                  widget.turns[i].barista,
                  widget.turns[i].baristaEn,
                  fromLearner: false,
                ),
                if (i < _said.length)
                  _Line(_said[i], widget.turns[i].phraseEn, fromLearner: true),
              ],
            ],
          ),
        ),
        if (!finished)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _controls(context),
            ),
          ),
      ],
    );
  }

  List<Widget> _controls(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final hint = Container(
      key: const ValueKey('cafe-hint'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.gattoYellowSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.lightbulb_outline, size: 18, color: AppColors.ink),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.voice ? _turn.phrase : _turn.phraseEn,
              style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    if (widget.voice) {
      return [
        hint,
        const SizedBox(height: 16),
        GestureDetector(
          key: const ValueKey('cafe-say'),
          onTapDown: (_) => _setHolding(true),
          onTapUp: (_) => _complete(),
          onTapCancel: () => _setHolding(false),
          child: ScaleTransition(
            scale: Tween(
              begin: 1.0,
              end: 1.04,
            ).animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut)),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              height: 72,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _holding ? AppColors.gattoYellow : AppColors.ink,
                borderRadius: BorderRadius.circular(36),
                border: Border.all(
                  color: _holding ? AppColors.ink : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _holding ? Icons.graphic_eq : Icons.mic_none,
                    color: _holding ? AppColors.onGattoYellow : AppColors.paper,
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      _holding
                          ? 'Listening… let go when you are done'
                          : 'Hold to say it',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: _holding
                            ? AppColors.onGattoYellow
                            : AppColors.paper,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Say it out loud. Nothing is recorded.',
          textAlign: TextAlign.center,
          style: text.bodySmall?.copyWith(color: AppColors.inkMuted),
        ),
      ];
    }
    return [
      hint,
      if (_wrong)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'Not quite. Try another one.',
            key: const ValueKey('cafe-wrong'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      const SizedBox(height: 4),
      for (final o in _turn.options)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: OutlinedButton(
            onPressed: () => _pick(o),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              foregroundColor: AppColors.ink,
              backgroundColor: AppColors.paperRaised,
              side: const BorderSide(color: AppColors.stone),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              textStyle: const TextStyle(
                fontFamily: onboardingBodyFont,
                fontSize: 17,
                fontWeight: FontWeight.w500,
              ),
            ),
            child: Text(o),
          ),
        ),
    ];
  }
}

class _Line extends StatelessWidget {
  const _Line(this.italian, this.english, {required this.fromLearner});

  final String italian;
  final String english;
  final bool fromLearner;

  @override
  Widget build(BuildContext context) {
    final fg = fromLearner ? AppColors.paper : AppColors.ink;
    return Align(
      alignment: fromLearner ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        constraints: const BoxConstraints(maxWidth: 320),
        decoration: BoxDecoration(
          color: fromLearner ? AppColors.ink : AppColors.paperRaised,
          border: fromLearner ? null : Border.all(color: AppColors.stone),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(fromLearner ? 18 : 4),
            bottomRight: Radius.circular(fromLearner ? 4 : 18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!fromLearner)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  'BARISTA',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w700,
                    color: AppColors.terracotta,
                  ),
                ),
              ),
            Text(
              italian,
              style: TextStyle(
                color: fg,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              english,
              style: TextStyle(color: fg.withValues(alpha: 0.72), fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}
