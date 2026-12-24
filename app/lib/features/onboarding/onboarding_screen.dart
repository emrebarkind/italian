import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../app/providers.dart';
import '../../data/analytics.dart';
import '../../data/review_prompt.dart';
import '../paywall/paywall_attributes.dart';
import '../paywall/paywall_service.dart';
import '../../domain/progress/streak.dart';
import '../../domain/user/learning_goal.dart';
import '../../domain/user/your_plan.dart';
import '../../domain/user/user_profile.dart';
import '../../ui/gatto_stage.dart';
import '../../ui/voice_dots.dart';
import '../gatto/gatto_mood.dart';
import '../reminders/reminder_scheduler.dart';
import 'first_words_scene.dart';
import 'instant_win.dart';
import 'level_test.dart';
import 'onboarding_script.dart';
import 'your_plan_card.dart';
import 'review_ask.dart';

/// One path: name, reason, interests, selfLevel, level (skipped for a
/// complete beginner), grammar (only when the word test reached A1 or
/// higher), minutes, reminder, then micPriming, scene, win,
/// plan, reviewAsk (not after a timed-out scene), the onboarding_win
/// paywall, save, Course.
enum _Step {
  name,
  goal,
  interests,
  selfLevel,
  level,
  grammar,
  minutes,
  reminder,
  micPriming,
  scene,
  win,
  plan,
  reviewAsk,
}

class _Bubble {
  const _Bubble(this.text, {required this.fromGatto});
  final String text;
  final bool fromGatto;
}

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  SceneVoice? _sceneVoice;
  final _bubbles = <_Bubble>[_Bubble(greeting.text, fromGatto: true)];
  final _scroll = ScrollController();
  final _nameCtrl = TextEditingController();
  final _interests = <String>[];
  final _answers = <({String wordId, bool known, bool isPseudo})>[];
  final _grammarAnswers = <({String itemId, bool correct})>[];
  List<GrammarItem> _grammarItems = const [];
  Cefr _wordLevel = Cefr.a0;

  _Step _step = _Step.name;
  String _name = '';
  LearningGoal _goal = LearningGoal.personalGrowth;
  bool _voice = false;
  bool _askingMic = false;
  SceneResult? _scene;
  String? _selfLevel;
  String? _reviewAnswer;
  int _stepIndex = 0;
  bool _completedLogged = false;
  late final DateTime _startedAt;
  Cefr _level = Cefr.a0;
  int _minutes = 10;
  String _reminder = '';
  bool _saving = false;
  bool _saveError = false;
  ({bool granted, String? timezone})? _reminderResult;

  @override
  void initState() {
    super.initState();
    _startedAt = ref.read(nowProvider)();
    final analytics = ref.read(analyticsProvider);
    analytics.onboardingStep(_Step.name.name);
    analytics.onboardingStepViewed(_Step.name.name, 0);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  void _say(ScriptLine line) =>
      _bubbles.add(_Bubble(line.text, fromGatto: true));
  void _reply(String text) => _bubbles.add(_Bubble(text, fromGatto: false));

  void _advance(void Function() change) {
    final previous = _step;
    setState(change);
    final analytics = ref.read(analyticsProvider);
    analytics.onboardingStep(_step.name);
    if (_step != previous) {
      analytics.onboardingStepCompleted(previous.name, _stepIndex);
      _stepIndex++;
      analytics.onboardingStepViewed(_step.name, _stepIndex);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  void _submitName() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    _advance(() {
      _name = name;
      _reply(name);
      _say(nicePlan(name));
      _say(askGoal);
      _step = _Step.goal;
    });
  }

  void _pickGoal(Choice c) => _advance(() {
    _goal = goalFromStored(goal: c.id);
    _reply(c.label);
    _say(askInterests);
    _step = _Step.interests;
  });

  void _toggleInterest(String id) => setState(() {
    if (_interests.contains(id)) {
      _interests.remove(id);
    } else if (_interests.length < maxInterests) {
      _interests.add(id);
    }
  });

  void _interestsDone() => _advance(() {
    _reply(
      interestChoices
          .where((c) => _interests.contains(c.id))
          .map((c) => c.label)
          .join(', '),
    );
    _say(askSelfLevel);
    _step = _Step.selfLevel;
  });

  void _pickSelfLevel(Choice c) => _advance(() {
    _selfLevel = c.id;
    _reply(c.label);
    if (c.id == 'beginner') {
      _level = Cefr.a0;
      _say(levelResult(_level));
      _say(askMinutes);
      _step = _Step.minutes;
    } else {
      _say(askLevel);
      _step = _Step.level;
    }
  });

  void _answerWord(bool known) {
    final w = levelTestWords[_answers.length];
    _answers.add((wordId: w.id, known: known, isPseudo: w.isPseudo));
    if (_answers.length < levelTestWords.length) {
      setState(() {});
      return;
    }
    _wordLevel = scoreLevelTest(_answers);
    _grammarItems = grammarItemsFor(_wordLevel);
    if (_grammarItems.isEmpty) {
      _advance(() => _placed(_wordLevel));
      return;
    }
    _advance(() {
      _say(askGrammar);
      _step = _Step.grammar;
    });
  }

  void _answerGrammar(int option) {
    final item = _grammarItems[_grammarAnswers.length];
    _grammarAnswers.add((itemId: item.id, correct: option == item.answer));
    if (_grammarAnswers.length < _grammarItems.length) {
      setState(() {});
      return;
    }
    _advance(
      () => _placed(
        scorePlacement(wordLevel: _wordLevel, grammar: _grammarAnswers),
      ),
    );
  }

  /// Inside [_advance]: the placement result, then the minutes question.
  void _placed(Cefr level) {
    _level = level;
    _say(levelResult(_level));
    _say(askMinutes);
    _step = _Step.minutes;
  }

  void _pickMinutes(int m) => _advance(() {
    _minutes = m;
    _reply(minuteLabel(m));
    _say(askReminder);
    _step = _Step.reminder;
  });

  void _finishReminder(String hhmm) => _advance(() {
    _reminder = hhmm;
    _reply(hhmm);
    // Where the course starts is shown on the Your plan screen.
    _say(micPriming);
    _step = _Step.micPriming;
  });

  /// The only place onboarding asks for the microphone.
  Future<void> _allowMic() async {
    if (_askingMic) return;
    setState(() => _askingMic = true);
    final granted = await ref.read(micPermissionProvider).request();
    if (!mounted) return;
    _startScene(voice: granted);
  }

  void _startScene({required bool voice}) => _advance(() {
    _voice = voice;
    _step = _Step.scene;
  });

  void _sceneFinished(SceneResult result) {
    ref
        .read(analyticsProvider)
        .onboardingAhaCompleted(
          phrasesCount: result.phrases.length,
          timedOut: result.timedOut,
          usedVoice: _voice,
        );
    _advance(() {
      _scene = result;
      _step = _Step.win;
    });
  }

  void _winDone() => _advance(() => _step = _Step.plan);

  void _planDone() {
    if (_scene!.timedOut) {
      unawaited(_openPaywall());
      return;
    }
    _advance(() => _step = _Step.reviewAsk);
    ref.read(analyticsProvider).reviewPromptShown();
  }

  Future<void> _answerReview(String answer) async {
    if (_saving || _paywallShown) return;
    ref.read(analyticsProvider).reviewPromptAnswered(answer);
    setState(() {
      _reviewAnswer = answer;
      _saving = true;
    });
    if (answer == 'yes') {
      try {
        await ref
            .read(reviewPromptProvider)
            .request()
            .timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    if (!mounted) return;
    _saving = false;
    await _openPaywall();
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 19, minute: 0),
    );
    if (t == null || !mounted) return;
    _finishReminder(
      '${t.hour.toString().padLeft(2, '0')}:'
      '${t.minute.toString().padLeft(2, '0')}',
    );
  }

  bool _paywallShown = false;

  UserProfile _draftProfile() => UserProfile(
    name: _name,
    goal: _goal,
    interests: List.of(_interests),
    measuredLevel: _level.name,
    dailyMinutes: _minutes,
    reminderTime: _reminder,
    timezone: DateTime.now().timeZoneName,
    streak: const StreakState.initial(),
    onboardingRoleplayDone: _scene != null,
    selfLevel: _selfLevel,
    reviewPromptAnswer: _reviewAnswer,
    highlightedPlan: 'annual',
    onboardingCompletedAt: ref.read(nowProvider)().toUtc(),
  );

  /// Shows the onboarding_win paywall once, then saves. Whatever the
  /// outcome (bought, declined, skipped), onboarding continues to Course.
  Future<void> _openPaywall() async {
    if (_saving) return;
    if (_paywallShown) return _save();
    _paywallShown = true;
    setState(() => _saving = true);
    final draft = _draftProfile();
    final wall = ref.read(paywallServiceProvider);
    final attributes = paywallAttributes(draft);
    try {
      await wall.setUserAttributes(attributes);
    } catch (_) {}
    ref
        .read(analyticsProvider)
        .paywallPresented('onboarding_win', draft.highlightedPlan!);
    try {
      await wall.present('onboarding_win', attributes);
    } catch (_) {}
    if (!mounted) return;
    _saving = false;
    await _save(draft);
  }

  void _logCompleted(UserProfile p) {
    if (_completedLogged) return;
    _completedLogged = true;
    final analytics = ref.read(analyticsProvider);
    final seconds = ref.read(nowProvider)().difference(_startedAt).inSeconds;
    analytics.onboardingCompleted(durationSec: seconds < 0 ? 0 : seconds);
    analytics.setUserProperties({
      'goal': p.goal.id,
      'self_level': p.selfLevel ?? 'unknown',
      'daily_minutes': p.dailyMinutes,
      'highlighted_plan': p.highlightedPlan ?? 'annual',
    });
  }

  Future<void> _save([UserProfile? draft]) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _saveError = false;
    });
    final router = GoRouter.of(context);
    // Ask for permission and schedule Gatto's reminders at the chosen time;
    // a denial or platform failure never blocks onboarding. Done once, so a
    // retried save does not ask again.
    final reminder = _reminderResult ??= await applyReminder(
      ref.read(reminderSchedulerProvider),
      _reminder,
    );
    final profile = (draft ?? _draftProfile()).copyWith(
      timezone: reminder.timezone,
    );
    try {
      await ref.read(userRepositoryProvider).saveOnboarding(profile);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = true;
        });
      }
      return;
    }
    _logCompleted(profile);
    router.go('/course');
  }

  @override
  Widget build(BuildContext context) {
    // No top safe area: Gatto's stage runs under the status bar.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        key: const ValueKey('screen-onboarding'),
        body: AnimatedSwitcher(
          duration: GattoMotion.quick,
          child: KeyedSubtree(
            key: ValueKey(_fullScreen ? _step : null),
            child: _buildBody(context),
          ),
        ),
      ),
    );
  }

  bool get _fullScreen =>
      _step == _Step.scene ||
      _step == _Step.win ||
      _step == _Step.plan ||
      _step == _Step.reviewAsk;

  Widget _buildBody(BuildContext context) {
    switch (_step) {
      case _Step.scene:
        return FirstWordsScene(
          voice: _voice,
          sceneVoice: _voice
              ? _sceneVoice ??= ref.read(sceneVoiceFactoryProvider)()
              : null,
          turns: firstWordsTurns(_name),
          intro: sceneIntro.text,
          onFinished: _sceneFinished,
        );
      case _Step.win:
        final scene = _scene!;
        return InstantWin(
          phrases: scene.phrases,
          completed: !scene.timedOut,
          onContinue: _winDone,
        );
      case _Step.plan:
        return _withSaveError(
          YourPlanCard(
            plan: buildYourPlan(level: _level, dailyMinutes: _minutes),
            busy: _saving || _paywallShown,
            onContinue: _planDone,
          ),
        );
      case _Step.reviewAsk:
        return _withSaveError(
          ReviewAsk(busy: _saving || _paywallShown, onAnswer: _answerReview),
        );
      default:
        return _buildQuestion(context);
    }
  }

  /// A full-screen step with the save error and a retry under it.
  Widget _withSaveError(Widget child) => Column(
    children: [
      Expanded(child: child),
      if (_saveError)
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _saveErrorText(context),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
    ],
  );

  Widget _saveErrorText(BuildContext context) => Text(
    "Sorry, we couldn't save your answers. Check your "
    'connection and try again.',
    key: const ValueKey('onboarding-save-error'),
    textAlign: TextAlign.center,
    style: TextStyle(color: Theme.of(context).colorScheme.error),
  );

  /// What Gatto has said since the learner's last answer. The last line
  /// is the question; the ones before it lead in.
  List<String> get _currentLines {
    final from = _bubbles.lastIndexWhere((b) => !b.fromGatto) + 1;
    return [for (final b in _bubbles.sublist(from)) b.text];
  }

  static const _questionSteps = [
    _Step.name,
    _Step.goal,
    _Step.interests,
    _Step.selfLevel,
    _Step.level,
    _Step.minutes,
    _Step.reminder,
    _Step.micPriming,
  ];

  /// One question per screen: Gatto on the stage asks it, and the answer
  /// sits right under it.
  Widget _buildQuestion(BuildContext context) {
    final c = GattoColors.of(context);
    final text = Theme.of(context).textTheme;
    final lines = _currentLines;
    final question = lines.isEmpty ? '' : lines.last;
    final at = _questionSteps.indexOf(_step);
    return LayoutBuilder(
      builder: (context, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: (box.maxHeight * 0.4).clamp(180.0, 380.0),
            child: GattoStage(
              mood: GattoMood.talking,
              scrim: false,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    GattoSpace.page,
                    GattoSpace.md,
                    GattoSpace.page,
                    GattoSpace.page,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Where we are in the questions.
                      Row(
                        children: [
                          for (var i = 0; i < _questionSteps.length; i++)
                            Expanded(
                              child: Container(
                                key: i == 0
                                    ? const ValueKey('onboarding-progress')
                                    : null,
                                height: 4,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: i <= at
                                      ? c.accent
                                      : c.onStage.withValues(alpha: 0.22),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const Spacer(),
                      const VoiceDots(state: VoiceState.speaking, size: 8),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              controller: _scroll,
              padding: EdgeInsets.fromLTRB(
                GattoSpace.page,
                GattoSpace.xl,
                GattoSpace.page,
                GattoSpace.lg + MediaQuery.paddingOf(context).bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final l in lines.take(lines.length - 1)) ...[
                    Text(
                      l,
                      style: text.bodyLarge?.copyWith(color: c.textMuted),
                    ),
                    const SizedBox(height: GattoSpace.sm),
                  ],
                  Text(
                    question,
                    style: question.length > 110
                        ? text.titleLarge?.copyWith(height: 1.3)
                        : text.headlineSmall?.copyWith(height: 1.2),
                  ),
                  const SizedBox(height: GattoSpace.xl),
                  _buildInput(context),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInput(BuildContext context) {
    switch (_step) {
      case _Step.name:
        return Row(
          children: [
            Expanded(
              child: TextField(
                controller: _nameCtrl,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _submitName(),
                autofocus: true,
                style: const TextStyle(fontSize: 18),
                decoration: const InputDecoration(hintText: 'Your name'),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: _submitName, child: const Text('Send')),
          ],
        );
      case _Step.micPriming:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              onPressed: _askingMic ? null : _allowMic,
              icon: const Icon(Icons.mic_none),
              label: const Text('Turn on microphone'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _askingMic ? null : () => _startScene(voice: false),
              child: const Text("Can't talk right now"),
            ),
          ],
        );
      case _Step.selfLevel:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final c in selfLevelChoices)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton(
                  onPressed: () => _pickSelfLevel(c),
                  child: Text(c.label),
                ),
              ),
          ],
        );
      case _Step.scene:
      case _Step.win:
      case _Step.plan:
      case _Step.reviewAsk:
        // Full-screen steps, built by _buildBody.
        return const SizedBox.shrink();
      case _Step.goal:
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in goalChoices)
              ActionChip(label: Text(c.label), onPressed: () => _pickGoal(c)),
          ],
        );
      case _Step.interests:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in interestChoices)
                  FilterChip(
                    label: Text(c.label),
                    selected: _interests.contains(c.id),
                    onSelected: (_) => _toggleInterest(c.id),
                  ),
              ],
            ),
            const SizedBox(height: GattoSpace.xl),
            FilledButton(
              onPressed: _interests.isEmpty ? null : _interestsDone,
              child: const Text('Done'),
            ),
          ],
        );
      case _Step.level:
        final w = levelTestWords[_answers.length];
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${_answers.length + 1} / ${levelTestWords.length}',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 8),
            Text(
              w.word,
              key: const ValueKey('level-word'),
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _answerWord(false),
                    child: const Text('Not sure'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: () => _answerWord(true),
                    child: const Text('I know it'),
                  ),
                ),
              ],
            ),
          ],
        );
      case _Step.grammar:
        final g = _grammarItems[_grammarAnswers.length];
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${_grammarAnswers.length + 1} / ${_grammarItems.length}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 8),
            Text(
              g.prompt,
              key: const ValueKey('grammar-prompt'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            for (final (i, o) in g.options.indexed)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton(
                  key: ValueKey('grammar-option-$i'),
                  onPressed: () => _answerGrammar(i),
                  child: Text(o),
                ),
              ),
          ],
        );
      case _Step.minutes:
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in minuteChoices)
              ActionChip(
                label: Text(minuteLabel(m)),
                onPressed: () => _pickMinutes(m),
              ),
          ],
        );
      case _Step.reminder:
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in reminderChoices)
              ActionChip(label: Text(t), onPressed: () => _finishReminder(t)),
            ActionChip(label: const Text('Pick a time'), onPressed: _pickTime),
          ],
        );
    }
  }
}
