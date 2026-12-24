import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/region_palette.dart';
import '../../domain/speech/phrase_match.dart';

/// One exchange: Gatto speaks, the learner answers with [phrase].
/// [options] (tap mode) holds [phrase] and two wrong answers.
@immutable
class SceneTurn {
  const SceneTurn({
    required this.gatto,
    required this.gattoEn,
    required this.phrase,
    required this.phraseEn,
    required this.options,
  });

  final String gatto;
  final String gattoEn;
  final String phrase;
  final String phraseEn;
  final List<String> options;
}

/// The learner's first Italian sentences: meeting Gatto (A0, essere).
/// Gender-neutral on purpose: "Sì, andiamo!" fits every learner.
List<SceneTurn> firstWordsTurns(String name) => [
  SceneTurn(
    gatto: 'Ciao! Come ti chiami?',
    gattoEn: "Hi! What's your name?",
    phrase: 'Mi chiamo $name.',
    phraseEn: 'My name is $name.',
    options: ['Mi chiamo $name.', 'Il conto, per favore.', 'Buonanotte!'],
  ),
  const SceneTurn(
    gatto: 'Piacere! Come stai?',
    gattoEn: 'Nice to meet you! How are you?',
    phrase: 'Bene, grazie. E tu?',
    phraseEn: 'Fine, thanks. And you?',
    options: ['Mi chiamo Gatto.', 'Bene, grazie. E tu?', 'Buonanotte!'],
  ),
  const SceneTurn(
    gatto: 'Benissimo! Iniziamo la prima lezione?',
    gattoEn: 'Great! Shall we start your first lesson?',
    phrase: 'Sì, andiamo!',
    phraseEn: "Yes, let's go!",
    options: ['Il conto, per favore.', 'Mi chiamo Gatto.', 'Sì, andiamo!'],
  ),
];

/// Gatto's voice and ears in the scene. Without one, voice mode only asks
/// the learner to say the phrase (nothing is recorded).
abstract class SceneVoice {
  /// Plays Gatto's line for turn [index].
  Future<void> playLine(int index);
  Future<void> startListening();

  /// What the learner said, or null when listening failed.
  Future<String?> stopListening();
  Future<void> dispose();
}

/// How the scene ended: the phrases the learner said, in order, and whether
/// the time ran out first.
@immutable
class SceneResult {
  const SceneResult({required this.phrases, required this.timedOut});
  final List<String> phrases;
  final bool timedOut;
}

/// A scripted, offline first conversation with Gatto, with a visible
/// time limit. Voice mode:
/// the learner holds "Say it", says the hinted phrase out loud and lets go
/// (nothing is recorded or scored). Tap mode: pick the right phrase of three.
class FirstWordsScene extends StatefulWidget {
  const FirstWordsScene({
    super.key,
    required this.voice,
    required this.onFinished,
    this.sceneVoice,
    this.intro,
    required this.turns,
    this.timeLimit = const Duration(seconds: 60),
  });

  final bool voice;
  final ValueChanged<SceneResult> onFinished;
  final SceneVoice? sceneVoice;

  /// Optional scene-setting line shown above the conversation.
  final String? intro;
  final List<SceneTurn> turns;
  final Duration timeLimit;

  @override
  State<FirstWordsScene> createState() => _FirstWordsSceneState();
}

class _FirstWordsSceneState extends State<FirstWordsScene> {
  final _said = <String>[];

  /// What the learner's bubbles show: what Gatto heard, else the phrase.
  final _shown = <String>[];
  bool _checking = false;
  int _misses = 0;
  String? _heard;

  SceneVoice? get _ears => widget.voice ? widget.sceneVoice : null;
  late final Timer _timer;
  int _elapsed = 0;
  bool _holding = false;
  bool _wrong = false;
  bool _done = false;

  int get _limit => widget.timeLimit.inSeconds;
  SceneTurn get _turn => widget.turns[_said.length];

  @override
  void initState() {
    super.initState();
    _speak();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      // Waiting for the server is not the learner's time.
      if (_checking) return;
      setState(() => _elapsed++);
      if (_elapsed >= _limit) _finish(timedOut: true);
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    unawaited(widget.sceneVoice?.dispose());
    super.dispose();
  }

  void _finish({required bool timedOut}) {
    if (_done) return;
    _done = true;
    _timer.cancel();
    widget.onFinished(SceneResult(phrases: List.of(_said), timedOut: timedOut));
  }

  void _speak() {
    final ears = _ears;
    if (ears == null || _said.length >= widget.turns.length) return;
    unawaited(ears.playLine(_said.length).catchError((_) {}));
  }

  void _complete([String? heard]) {
    if (_done) return;
    setState(() {
      _shown.add(heard ?? _turn.phrase);
      _said.add(_turn.phrase);
      _holding = false;
      _wrong = false;
      _heard = null;
      _misses = 0;
    });
    if (_said.length == widget.turns.length) {
      _finish(timedOut: false);
    } else {
      _speak();
    }
  }

  Future<void> _press() async {
    final ears = _ears;
    setState(() => _holding = true);
    if (ears == null) return;
    try {
      await ears.startListening();
    } catch (_) {}
  }

  Future<void> _release() async {
    final ears = _ears;
    if (ears == null) {
      _complete();
      return;
    }
    if (_checking) return;
    setState(() {
      _holding = false;
      _checking = true;
    });
    String? heard;
    try {
      heard = await ears.stopListening();
    } catch (_) {}
    if (!mounted || _done) return;
    setState(() => _checking = false);
    if (heard == null) {
      // Listening failed: never block the learner's first minute.
      _complete();
    } else if (phraseMatches(heard, _turn.phrase)) {
      _complete(heard);
    } else if (_misses >= 1) {
      _complete(heard);
    } else {
      setState(() {
        _misses++;
        _heard = heard!.trim().isEmpty ? '…' : heard.trim();
      });
    }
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
              const Icon(Icons.waving_hand_outlined),
              const SizedBox(width: 8),
              Text('Meet Gatto', style: text.titleLarge),
              const Spacer(),
              Text(
                _clock,
                key: const ValueKey('scene-timer'),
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
                    widget.turns[i].gatto,
                    widget.turns[i].gattoEn,
                    fromLearner: false,
                  ),
                  if (i < _said.length)
                    _Line(
                      _shown[i],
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
        key: const ValueKey('scene-hint'),
        avatar: const Icon(Icons.lightbulb_outline, size: 18),
        label: Text(widget.voice ? _turn.phrase : _turn.phraseEn),
      ),
    );
    if (widget.voice) {
      return [
        hint,
        const SizedBox(height: 8),
        GestureDetector(
          key: const ValueKey('scene-say'),
          onTapDown: (_) => unawaited(_press()),
          onTapUp: (_) => unawaited(_release()),
          onTapCancel: () => _ears == null
              ? setState(() => _holding = false)
              : unawaited(_release()),
          child: Container(
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _holding ? AppColors.gattoYellow : scheme.primary,
              borderRadius: BorderRadius.circular(32),
            ),
            child: Text(
              _checking
                  ? 'Gatto is listening…'
                  : _holding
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
        if (_heard != null)
          Text(
            'I heard "$_heard". Try again: ${_turn.phrase}',
            key: const ValueKey('scene-heard'),
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.error),
          )
        else if (_ears == null)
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
            key: const ValueKey('scene-wrong'),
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
