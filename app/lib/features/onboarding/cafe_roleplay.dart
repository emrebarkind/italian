import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/region_palette.dart';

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

class _CafeRoleplayState extends State<CafeRoleplay> {
  final _said = <String>[];
  late final Timer _timer;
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
    super.dispose();
  }

  void _finish({required bool timedOut}) {
    if (_done) return;
    _done = true;
    _timer.cancel();
    widget.onFinished(CafeResult(phrases: List.of(_said), timedOut: timedOut));
  }

  void _complete() {
    if (_done) return;
    setState(() {
      _said.add(_turn.phrase);
      _holding = false;
      _wrong = false;
    });
    if (_said.length == widget.turns.length) _finish(timedOut: false);
  }

  void _pick(String option) {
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.local_cafe_outlined),
              const SizedBox(width: 8),
              Text('Bar in Rome', style: text.titleLarge),
              const Spacer(),
              Text(
                _clock,
                key: const ValueKey('cafe-timer'),
                style: text.titleLarge,
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: 1 - _elapsed / _limit),
          const SizedBox(height: 8),
          if (widget.intro != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(widget.intro!, style: text.bodyMedium),
            ),
          Text(
            '${(_said.length + 1).clamp(1, widget.turns.length)} / '
            '${widget.turns.length}',
            style: text.labelMedium,
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(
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
                    _Line(
                      _said[i],
                      widget.turns[i].phraseEn,
                      fromLearner: true,
                    ),
                ],
              ],
            ),
          ),
          if (!finished) ..._controls(context),
        ],
      ),
    );
  }

  List<Widget> _controls(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hint = Align(
      alignment: Alignment.centerLeft,
      child: Chip(
        key: const ValueKey('cafe-hint'),
        avatar: const Icon(Icons.lightbulb_outline, size: 18),
        label: Text(widget.voice ? _turn.phrase : _turn.phraseEn),
      ),
    );
    if (widget.voice) {
      return [
        hint,
        const SizedBox(height: 8),
        GestureDetector(
          key: const ValueKey('cafe-say'),
          onTapDown: (_) => setState(() => _holding = true),
          onTapUp: (_) => _complete(),
          onTapCancel: () => setState(() => _holding = false),
          child: Container(
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _holding ? AppColors.gattoYellow : scheme.primary,
              borderRadius: BorderRadius.circular(32),
            ),
            child: Text(
              _holding
                  ? 'Listening… let go when you are done'
                  : 'Hold to say it',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: _holding ? AppColors.onGattoYellow : scheme.onPrimary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Say it out loud. Nothing is recorded.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ];
    }
    return [
      hint,
      if (_wrong)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Not quite. Try another one.',
            key: const ValueKey('cafe-wrong'),
            style: TextStyle(color: scheme.error),
          ),
        ),
      const SizedBox(height: 8),
      for (final o in _turn.options)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: OutlinedButton(onPressed: () => _pick(o), child: Text(o)),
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
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: fromLearner ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: const BoxConstraints(maxWidth: 320),
        decoration: BoxDecoration(
          color: fromLearner ? scheme.primaryContainer : Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              italian,
              style: const TextStyle(color: AppColors.ink, fontSize: 16),
            ),
            const SizedBox(height: 2),
            Text(
              english,
              style: TextStyle(
                color: AppColors.ink.withValues(alpha: 0.7),
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
