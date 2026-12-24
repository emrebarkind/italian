import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../domain/content/models.dart';
import '../../domain/content/pattern_audio.dart';
import '../../domain/speech/phrase_match.dart';
import '../../domain/speech/speaking_ladder.dart';
import '../../ui/gatto_bubble.dart';
import '../../ui/gatto_button.dart';
import '../../ui/gatto_stage.dart';
import '../../ui/speak_controls.dart';
import 'pattern_voice.dart';

/// Lower case, no punctuation, single spaces: "Piacere!" == "piacere".
String normalizeAnswer(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r"[^\p{L}\p{N}' ]", unicode: true), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Where an anticipate rung is.
enum _Answer { counting, ready, listening, checking, answered }

/// The Say step's speaking practice: for each pattern, listen, shadow,
/// anticipate and make it yours (see [LadderRung]).
///
/// Spoken answers are checked with [phraseMatches] on the `transcribeSpeech`
/// text and get friendly feedback only. Without a [voice], a microphone or a
/// transcript, the step falls back to reading, typing and self-report, so it
/// can always finish. [onDone] gets the scored answers (speaking evidence).
class SpeakingLadder extends StatefulWidget {
  const SpeakingLadder({
    super.key,
    required this.patterns,
    required this.onDone,
    this.voice,
    this.requestMic,
    this.words = const [],
  });

  final List<LessonPattern> patterns;
  final ValueChanged<SpeakingTally> onDone;
  final PatternVoice? voice;

  /// Asks for the microphone (once, the first time it is needed).
  final Future<bool> Function()? requestMic;

  /// The day's words: a word recording that says exactly a pattern is
  /// played instead of the server's voicing.
  final List<Word> words;

  @override
  State<SpeakingLadder> createState() => _SpeakingLadderState();
}

class _SpeakingLadderState extends State<SpeakingLadder> {
  late final List<LadderStep> _steps = ladderSteps(widget.patterns.length);
  final _tally = SpeakingTally();
  final _input = TextEditingController();
  int _index = 0;
  bool _finished = false;

  // Per step.
  bool _showText = false;
  bool _audioFailed = false;
  _Answer _answer = _Answer.counting;
  bool? _matched;

  /// What speech recognition heard, shown next to the right sentence.
  String? _heard;
  bool _unheard = false;
  bool _typedWrong = false;
  bool _shadowing = false;
  bool _shadowed = false;
  final _samples = <double>[];
  StreamSubscription<double>? _loudness;
  Timer? _shadowTail;

  // For the whole ladder.
  bool? _mic;
  bool _typed = false;

  PatternVoice? get _voice => widget.voice;
  LadderStep get _step => _steps[_index];
  LessonPattern get _pattern => widget.patterns[_step.patternIndex];

  /// What the current rung asks for and whether its Italian stays hidden.
  ({LessonPattern target, bool textHidden}) get _ask =>
      _step.rung == LadderRung.makeItYours
      ? makeItYours(_pattern)
      : (target: _pattern, textHidden: false);

  @override
  void initState() {
    super.initState();
    if (_steps.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _finish());
    } else {
      _enter();
    }
  }

  @override
  void dispose() {
    _shadowTail?.cancel();
    unawaited(_loudness?.cancel());
    if (_shadowing) unawaited(_voice?.cancelListening());
    _input.dispose();
    super.dispose();
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    widget.onDone(_tally);
  }

  /// Sets up the current step.
  void _enter() {
    _showText = _voice == null;
    _audioFailed = false;
    _answer = _typed ? _Answer.ready : _Answer.counting;
    _matched = null;
    _heard = null;
    _unheard = false;
    _typedWrong = false;
    _shadowed = false;
    _samples.clear();
    _input.clear();
    if (_step.rung == LadderRung.listen) unawaited(_play(_pattern));
  }

  void _next() {
    unawaited(_voice?.stopPlaying());
    if (_index + 1 >= _steps.length) {
      _finish();
      return;
    }
    setState(() {
      _index++;
      _enter();
    });
  }

  Future<void> _play(LessonPattern p) async {
    final voice = _voice;
    if (voice == null) return;
    try {
      await voice.play(
        p.italian,
        audioUrl: exactWordAudio(p.italian, widget.words),
      );
    } catch (_) {
      // No audio: the text is the model instead.
      if (mounted) {
        setState(() {
          _audioFailed = true;
          _showText = true;
        });
      }
    }
  }

  Future<bool> _askMic() async {
    if (_mic != null) return _mic!;
    var ok = false;
    try {
      ok = await (widget.requestMic?.call() ?? Future.value(false));
    } catch (_) {}
    if (mounted) setState(() => _mic = ok);
    return ok;
  }

  // Shadow: speak along with the model. The recording is thrown away.
  Future<void> _speakAlong() async {
    final voice = _voice;
    if (voice == null || _shadowing) return;
    final mic = await _askMic();
    if (!mounted) return;
    setState(() {
      _shadowing = mic;
      _samples.clear();
    });
    if (mic) {
      try {
        await voice.startListening();
        _loudness = voice.loudness().listen((db) {
          if (mounted) setState(() => _samples.add(db));
        });
      } catch (_) {
        if (mounted) setState(() => _shadowing = false);
      }
    }
    await _play(_pattern);
    if (!mounted) return;
    if (!_shadowing) {
      setState(() => _shadowed = true);
      return;
    }
    // A short tail: learners finish a little after the model.
    _shadowTail = Timer(const Duration(milliseconds: 600), () async {
      unawaited(_loudness?.cancel());
      _loudness = null;
      try {
        await voice.cancelListening();
      } catch (_) {}
      if (mounted) {
        setState(() {
          _shadowing = false;
          _shadowed = true;
        });
      }
    });
  }

  // Anticipate and make it yours.
  Future<void> _countdownDone() async {
    if (_voice != null && !_typed) await _askMic();
    if (!mounted) return;
    setState(() {
      if (_voice != null && _mic == false) _typed = true;
      _answer = _Answer.ready;
    });
  }

  Future<void> _press() async {
    final voice = _voice;
    if (voice == null || _answer != _Answer.ready) return;
    setState(() => _answer = _Answer.listening);
    try {
      await voice.startListening();
    } catch (_) {}
  }

  Future<void> _release() async {
    final voice = _voice;
    if (voice == null || _answer != _Answer.listening) return;
    setState(() => _answer = _Answer.checking);
    String? heard;
    try {
      heard = await voice.stopListening();
    } catch (_) {}
    if (!mounted) return;
    final target = _ask.target;
    setState(() {
      _answer = _Answer.answered;
      if (heard == null) {
        // Listening failed: the learner says it with the model instead.
        _unheard = true;
      } else {
        _heard = heard;
        _matched = phraseMatches(heard, target.italian);
        _tally.add(matched: _matched!);
      }
    });
    unawaited(_play(target));
  }

  void _check() {
    final target = _ask.target;
    final right =
        normalizeAnswer(_input.text) == normalizeAnswer(target.italian);
    setState(() {
      _answer = _Answer.answered;
      _matched = right ? true : null;
      _typedWrong = !right;
    });
    unawaited(_play(target));
  }

  void _reveal() {
    setState(() => _answer = _Answer.answered);
    unawaited(_play(_ask.target));
  }

  void _retry() => setState(() {
    _answer = _Answer.ready;
    _matched = null;
    _heard = null;
    _unheard = false;
    _typedWrong = false;
    _input.clear();
  });

  @override
  Widget build(BuildContext context) {
    if (_finished || _steps.isEmpty) return const SizedBox.shrink();
    final c = GattoColors.of(context);
    final text = Theme.of(context).textTheme;
    final (label, line) = switch (_step.rung) {
      LadderRung.listen => ('Listen', 'Listen first. What do you hear?'),
      LadderRung.shadow => ('Shadow', 'Now say it with me, at the same time.'),
      LadderRung.anticipate => ('Anticipate', 'How do you say this?'),
      LadderRung.makeItYours => (
        'Make it yours',
        _pattern.variant == null
            ? 'Once more, from memory.'
            : 'Same pattern, new words.',
      ),
    };
    return Column(
      key: const ValueKey('speaking-ladder'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              GattoSpace.page,
              GattoSpace.lg,
              GattoSpace.page,
              GattoSpace.lg,
            ),
            children: [
              Row(
                children: [
                  Text(
                    label,
                    key: const ValueKey('ladder-rung'),
                    style: text.titleMedium,
                  ),
                  const Spacer(),
                  Text(
                    '${_step.patternIndex + 1} / ${widget.patterns.length}',
                    style: text.bodySmall?.copyWith(color: c.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: GattoSpace.sm),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: (_index + 1) / _steps.length,
                  minHeight: 4,
                  color: c.accent,
                  backgroundColor: c.surfaceMuted,
                ),
              ),
              const SizedBox(height: GattoSpace.lg),
              // Gatto asks; the learner answers.
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const GattoPortrait(size: 48, ring: true),
                  const SizedBox(width: GattoSpace.sm),
                  Flexible(child: GattoBubble.text(line, fontSize: 15)),
                ],
              ),
              const SizedBox(height: GattoSpace.xl),
              ..._body(context),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            GattoSpace.page,
            0,
            GattoSpace.page,
            GattoSpace.lg + MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _actions(),
          ),
        ),
      ],
    );
  }

  Widget _italian(
    String italian, {
    Key key = const ValueKey('ladder-italian'),
  }) => Text(
    italian,
    key: key,
    textAlign: TextAlign.center,
    style: Theme.of(context).textTheme.headlineSmall,
  );

  Widget _english(String english, {bool cue = false}) {
    final text = Theme.of(context).textTheme;
    return Text(
      english,
      textAlign: TextAlign.center,
      style: cue
          ? text.headlineSmall
          : text.bodyLarge?.copyWith(color: GattoColors.of(context).textMuted),
    );
  }

  Widget _showTextButton() => Center(
    child: GattoButton(
      key: const ValueKey('ladder-show-text'),
      label: 'Show text',
      kind: GattoButtonKind.ghost,
      expand: false,
      icon: CupertinoIcons.eye,
      onPressed: () => setState(() => _showText = true),
    ),
  );

  List<Widget> _body(BuildContext context) {
    final c = GattoColors.of(context);
    final text = Theme.of(context).textTheme;
    switch (_step.rung) {
      case LadderRung.listen:
        return [
          if (_showText) _italian(_pattern.italian) else _showTextButton(),
          const SizedBox(height: GattoSpace.sm),
          _english(_pattern.english),
          if (_audioFailed) ...[
            const SizedBox(height: GattoSpace.md),
            Text(
              'I can’t play it right now. Read it out loud instead.',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: c.textMuted),
            ),
          ],
        ];
      case LadderRung.shadow:
        return [
          _italian(_pattern.italian),
          const SizedBox(height: GattoSpace.sm),
          _english(_pattern.english),
          const SizedBox(height: GattoSpace.xl),
          if (_shadowing)
            LoudnessEnvelope(
              key: const ValueKey('ladder-envelope'),
              samples: List.of(_samples),
            )
          else
            Text(
              _voice == null
                  ? 'Say it out loud.'
                  : 'Tap Speak along and say it with Gatto. '
                        'Nothing is recorded.',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: c.textMuted),
            ),
        ];
      case LadderRung.anticipate:
      case LadderRung.makeItYours:
        return _answerBody(context);
    }
  }

  List<Widget> _answerBody(BuildContext context) {
    final c = GattoColors.of(context);
    final text = Theme.of(context).textTheme;
    final ask = _ask;
    final answered = _answer == _Answer.answered;
    return [
      _english(ask.target.english, cue: true),
      const SizedBox(height: GattoSpace.xl),
      if (_answer == _Answer.counting)
        Center(
          child: CountdownRing(
            key: const ValueKey('ladder-countdown'),
            duration: anticipateCountdown,
            onDone: () => unawaited(_countdownDone()),
          ),
        ),
      if (_typed && !answered)
        TextField(
          key: const ValueKey('ladder-input'),
          controller: _input,
          textCapitalization: TextCapitalization.sentences,
          onSubmitted: (_) => _check(),
          decoration: const InputDecoration(hintText: 'Type it in Italian'),
        ),
      if (!_typed && _voice == null && _answer == _Answer.ready)
        Text(
          'Say it out loud, then check.',
          textAlign: TextAlign.center,
          style: text.bodySmall?.copyWith(color: c.textMuted),
        ),
      if (answered) ...[
        if (_matched != null || _unheard || _typedWrong)
          Text(
            _typedWrong
                ? 'Almost. It is: ${ask.target.italian}'
                : _unheard
                ? "I couldn't hear that. Say it with me once more."
                : speakingFeedback(matched: _matched!),
            key: ValueKey(
              _typedWrong
                  ? 'ladder-typed-wrong'
                  : _unheard
                  ? 'ladder-self-report'
                  : 'ladder-feedback',
            ),
            textAlign: TextAlign.center,
            style: text.titleMedium?.copyWith(
              color: _matched == true ? c.success : c.text,
            ),
          ),
        if (heardLine(_heard) case final line?) ...[
          const SizedBox(height: GattoSpace.sm),
          Text(
            line,
            key: const ValueKey('ladder-heard'),
            textAlign: TextAlign.center,
            style: text.bodyLarge?.copyWith(color: c.textMuted),
          ),
        ],
        const SizedBox(height: GattoSpace.md),
        if (_typedWrong)
          const SizedBox.shrink()
        else if (ask.textHidden && !_showText)
          _showTextButton()
        else
          _italian(ask.target.italian),
      ],
    ];
  }

  List<Widget> _actions() {
    switch (_step.rung) {
      case LadderRung.listen:
        return [
          if (_voice != null && !_audioFailed) ...[
            GattoButton(
              key: const ValueKey('ladder-play'),
              label: 'Play again',
              kind: GattoButtonKind.quiet,
              icon: CupertinoIcons.speaker_2_fill,
              onPressed: () => unawaited(_play(_pattern)),
            ),
            const SizedBox(height: GattoSpace.sm),
          ],
          _nextButton(),
        ];
      case LadderRung.shadow:
        final canShadow = _voice != null && !_audioFailed;
        return [
          if (canShadow) ...[
            GattoButton(
              key: const ValueKey('ladder-speak-along'),
              label: _shadowing
                  ? 'Speaking along…'
                  : _shadowed
                  ? 'Again'
                  : 'Speak along',
              icon: CupertinoIcons.waveform,
              kind: _shadowed ? GattoButtonKind.quiet : GattoButtonKind.action,
              onPressed: _shadowing ? null : () => unawaited(_speakAlong()),
            ),
            const SizedBox(height: GattoSpace.sm),
          ],
          _nextButton(
            kind: !canShadow || _shadowed
                ? GattoButtonKind.action
                : GattoButtonKind.quiet,
          ),
        ];
      case LadderRung.anticipate:
      case LadderRung.makeItYours:
        if (_answer == _Answer.answered) {
          return [
            if (_matched == false) ...[
              GattoButton(
                key: const ValueKey('ladder-retry'),
                label: 'Try again',
                kind: GattoButtonKind.quiet,
                icon: CupertinoIcons.arrow_counterclockwise,
                onPressed: _retry,
              ),
              const SizedBox(height: GattoSpace.sm),
            ],
            _nextButton(),
          ];
        }
        return [
          if (_typed)
            GattoButton(
              key: const ValueKey('ladder-check'),
              label: 'Check',
              onPressed: _check,
            )
          else if (_answer != _Answer.counting && _voice == null)
            GattoButton(
              key: const ValueKey('ladder-reveal'),
              label: 'Show me',
              onPressed: _reveal,
            )
          else if (_answer != _Answer.counting)
            HoldToSpeakButton(
              key: const ValueKey('ladder-hold'),
              listening: _answer == _Answer.listening,
              checking: _answer == _Answer.checking,
              onPress: () => unawaited(_press()),
              onRelease: () => unawaited(_release()),
            ),
          if (!_typed && _voice != null) ...[
            const SizedBox(height: GattoSpace.xs),
            GattoButton(
              key: const ValueKey('ladder-type-instead'),
              label: 'Type instead',
              kind: GattoButtonKind.ghost,
              onPressed:
                  _answer == _Answer.listening || _answer == _Answer.checking
                  ? null
                  : () => setState(() {
                      _typed = true;
                      _answer = _Answer.ready;
                    }),
            ),
          ],
        ];
    }
  }

  Widget _nextButton({GattoButtonKind kind = GattoButtonKind.action}) =>
      GattoButton(
        key: const ValueKey('ladder-next'),
        label: 'Next',
        kind: kind,
        trailingIcon: CupertinoIcons.arrow_right,
        onPressed: _shadowing ? null : _next,
      );
}
