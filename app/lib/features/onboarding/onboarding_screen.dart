import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/providers.dart';
import '../../data/analytics.dart';
import '../../data/purchases.dart';
import '../../data/review_prompt.dart';
import '../paywall/paywall_attributes.dart';
import '../paywall/paywall_service.dart';
import '../../domain/progress/streak.dart';
import '../../domain/time/local_date.dart';
import '../../domain/user/readiness_plan.dart';
import '../../domain/user/trip_countdown.dart';
import '../../domain/user/user_profile.dart';
import '../reminders/reminder_scheduler.dart';
import 'cafe_roleplay.dart';
import 'instant_win.dart';
import 'level_test.dart';
import 'onboarding_kit.dart';
import 'onboarding_script.dart';
import 'readiness_plan_card.dart';
import 'review_ask.dart';

/// Both paths start with name and path. General: reason, interests,
/// selfLevel, level, minutes, reminder. Trip: cities, tripDate, fear,
/// selfLevel, level, minutes, reminder, plan. `level` is skipped for a
/// complete beginner. Both then share the funnel: micPriming, cafe, win,
/// readiness, reviewAsk (not after a timed-out café), the onboarding_win
/// paywall, save, Today.
enum _Step {
  name,
  path,
  reason,
  cities,
  tripDate,
  fear,
  interests,
  selfLevel,
  level,
  minutes,
  reminder,
  plan,
  micPriming,
  cafe,
  win,
  readiness,
  reviewAsk,
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _formatDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  /// What Gatto said since the learner's last answer; the last line is the
  /// current question.
  final _lines = <String>[greeting.text];
  final _nameCtrl = TextEditingController();
  final _interests = <String>[];
  final _cities = <String>[];
  final _answers = <({String wordId, bool known, bool isPseudo})>[];

  _Step _step = _Step.name;
  String _name = '';
  String _reason = '';
  LearningPath _path = LearningPath.general;
  DateTime? _tripDate;
  String? _fear;
  String _tripDateLabel = '';
  bool _voice = false;
  bool _askingMic = false;
  CafeResult? _cafe;
  String? _selfLevel;
  String? _reviewAnswer;
  bool _pathChosen = false;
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
    analytics.onboardingStepViewed(_Step.name.name, 0, _pathName);
  }

  String get _pathName => _pathChosen ? _path.name : 'unknown';

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _say(ScriptLine line) => _lines.add(line.text);

  /// The learner answered: Gatto's next lines start a fresh screen.
  void _reply() => _lines.clear();

  void _advance(void Function() change) {
    final previous = _step;
    setState(change);
    final analytics = ref.read(analyticsProvider);
    analytics.onboardingStep(_step.name);
    if (_step != previous) {
      analytics.onboardingStepCompleted(previous.name, _stepIndex, _pathName);
      _stepIndex++;
      analytics.onboardingStepViewed(_step.name, _stepIndex, _pathName);
    }
  }

  void _submitName() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;
    _advance(() {
      _name = name;
      _reply();
      _say(nicePlan(name));
      _say(askPath);
      _step = _Step.path;
    });
  }

  void _pickPath(Choice c) => _advance(() {
    _reply();
    _pathChosen = true;
    if (c.id == 'trip') {
      _path = LearningPath.trip;
      _reason = 'travel';
      _say(askCities);
      _step = _Step.cities;
    } else {
      _path = LearningPath.general;
      _say(askReason);
      _step = _Step.reason;
    }
  });

  void _toggleCity(String id) => setState(() {
    if (!_cities.remove(id)) _cities.add(id);
  });

  void _citiesDone() => _advance(() {
    _reply();
    _say(askTripDate);
    _step = _Step.tripDate;
  });

  Future<void> _pickTripDate() async {
    final today = dateOnly(ref.read(nowProvider)());
    final picked = await ref.read(tripDatePickerProvider)(
      context,
      today,
      DateTime(today.year, today.month, today.day + 365),
    );
    if (picked == null || !mounted) return;
    _setTripDate(dateOnly(picked), _formatDate(picked));
  }

  void _setTripDate(DateTime? date, String label) => _advance(() {
    _tripDate = date;
    _tripDateLabel = label;
    _reply();
    _say(askFear);
    _step = _Step.fear;
  });

  void _pickFear(Choice c) => _advance(() {
    _fear = c.id;
    _reply();
    _say(askSelfLevel);
    _step = _Step.selfLevel;
  });

  void _pickReason(Choice c) => _advance(() {
    _reason = c.id;
    _reply();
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
    _reply();
    _say(askSelfLevel);
    _step = _Step.selfLevel;
  });

  void _pickSelfLevel(Choice c) => _advance(() {
    _selfLevel = c.id;
    _reply();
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
    _advance(() {
      _reply();
      _level = scoreLevelTest(_answers);
      _say(levelResult(_level));
      _say(askMinutes);
      _step = _Step.minutes;
    });
  }

  void _pickMinutes(int m) => _advance(() {
    _minutes = m;
    _reply();
    _say(askReminder);
    _step = _Step.reminder;
  });

  void _finishReminder(String hhmm) => _advance(() {
    _reminder = hhmm;
    _reply();
    if (_path == LearningPath.trip) {
      _say(
        planLine(
          cities: _cities,
          daysUntil: daysUntilTrip(_tripDate, ref.read(nowProvider)()),
        ),
      );
      _step = _Step.plan;
      return;
    }
    _say(startRome);
    if (_level != Cefr.a0) _say(skipAhead);
    _say(micPriming);
    _step = _Step.micPriming;
  });

  void _planDone() => _advance(() {
    _reply();
    _say(micPriming);
    _step = _Step.micPriming;
  });

  /// The only place onboarding asks for the microphone.
  Future<void> _allowMic() async {
    if (_askingMic) return;
    setState(() => _askingMic = true);
    final granted = await ref.read(micPermissionProvider).request();
    if (!mounted) return;
    _startCafe(voice: granted);
  }

  void _startCafe({required bool voice}) => _advance(() {
    _voice = voice;
    _step = _Step.cafe;
  });

  void _cafeFinished(CafeResult result) {
    ref
        .read(analyticsProvider)
        .onboardingAhaCompleted(
          phrasesCount: result.phrases.length,
          timedOut: result.timedOut,
          usedVoice: _voice,
        );
    _advance(() {
      _cafe = result;
      _step = _Step.win;
    });
  }

  void _winDone() {
    if (_step != _Step.win) return;
    _advance(() => _step = _Step.readiness);
  }

  void _readinessDone() {
    if (_step != _Step.readiness) return;
    if (_cafe!.timedOut) {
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
    reason: _reason,
    interests: List.of(_interests),
    measuredLevel: _level.name,
    dailyMinutes: _minutes,
    reminderTime: _reminder,
    timezone: DateTime.now().timeZoneName,
    streak: const StreakState.initial(),
    path: _path,
    tripCities: List.of(_cities),
    tripDate: _tripDate,
    biggestFear: _fear,
    onboardingRoleplayDone: _cafe != null,
    selfLevel: _selfLevel,
    reviewPromptAnswer: _reviewAnswer,
    highlightedPlan: highlightedPlanFor(_path),
    onboardingCompletedAt: ref.read(nowProvider)().toUtc(),
  );

  /// Shows the onboarding_win paywall once, then saves. Whatever the
  /// outcome (bought, declined, skipped), onboarding continues to Today.
  Future<void> _openPaywall() async {
    if (_saving) return;
    if (_paywallShown) return _save();
    _paywallShown = true;
    setState(() => _saving = true);
    final draft = _draftProfile();
    final wall = ref.read(paywallServiceProvider);
    final attributes = paywallAttributes(draft, ref.read(nowProvider)());
    ref.read(purchasesProvider).setTripDate(draft.tripDate);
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
    analytics.onboardingCompleted(
      path: p.path.name,
      durationSec: seconds < 0 ? 0 : seconds,
    );
    analytics.setUserProperties({
      'learning_path': p.path.name,
      'primary_fear': p.biggestFear ?? 'none',
      'self_level': p.selfLevel ?? 'unknown',
      'trip_city_primary': p.tripCities.firstOrNull ?? 'none',
      'daily_minutes': p.dailyMinutes,
      'highlighted_plan': p.highlightedPlan ?? highlightedPlanFor(p.path),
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
    router.go('/today');
  }

  @override
  Widget build(BuildContext context) {
    final fullScreen = _fullScreenSteps.contains(_step);
    // The Builder gives the steps a context under the shadcn theme.
    return OnboardingShad(
      child: Theme(
        data: onboardingMaterialTheme(Theme.of(context)),
        child: Builder(
          builder: (context) => Scaffold(
            key: const ValueKey('screen-onboarding'),
            body: SafeArea(
              child: AnimatedSwitcher(
                duration: onboardingTransitionDuration,
                transitionBuilder: onboardingTransition,
                layoutBuilder: onboardingLayout,
                child: KeyedSubtree(
                  key: ValueKey(fullScreen ? _step.name : 'questions'),
                  child: fullScreen
                      ? _buildFullScreen(context)
                      : _buildQuestions(context),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static const _fullScreenSteps = {
    _Step.cafe,
    _Step.win,
    _Step.readiness,
    _Step.reviewAsk,
  };

  static const _generalOrder = [
    _Step.name,
    _Step.path,
    _Step.reason,
    _Step.interests,
    _Step.selfLevel,
    _Step.level,
    _Step.minutes,
    _Step.reminder,
    _Step.micPriming,
  ];

  static const _tripOrder = [
    _Step.name,
    _Step.path,
    _Step.cities,
    _Step.tripDate,
    _Step.fear,
    _Step.selfLevel,
    _Step.level,
    _Step.minutes,
    _Step.reminder,
    _Step.plan,
    _Step.micPriming,
  ];

  /// Share of the question steps done, counting the current one. The level
  /// test fills in word by word.
  double get _progress {
    final order = _path == LearningPath.trip ? _tripOrder : _generalOrder;
    final i = order.indexOf(_step);
    if (i < 0) return 1;
    var done = i + 1.0;
    if (_step == _Step.level) {
      done = i + _answers.length / levelTestWords.length;
    }
    return done / (order.length + 1);
  }

  Widget _buildFullScreen(BuildContext context) {
    switch (_step) {
      case _Step.cafe:
        return CafeRoleplay(
          voice: _voice,
          intro: cafeIntro.text,
          onFinished: _cafeFinished,
        );
      case _Step.win:
        final cafe = _cafe!;
        return InstantWin(
          phrases: cafe.phrases,
          completed: !cafe.timedOut,
          onContinue: _winDone,
        );
      case _Step.readiness:
        return _withSaveError(
          ReadinessPlanCard(
            plan: buildReadinessPlan(
              path: _path,
              cities: _cities,
              daysUntilTrip: daysUntilTrip(_tripDate, ref.read(nowProvider)()),
              dailyMinutes: _minutes,
              biggestFear: _fear,
            ),
            busy: _saving || _paywallShown,
            onContinue: _readinessDone,
          ),
        );
      default:
        return _withSaveError(
          ReviewAsk(busy: _saving || _paywallShown, onAnswer: _answerReview),
        );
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
              ShadAlert.destructive(
                key: const ValueKey('onboarding-save-error'),
                icon: const Icon(LucideIcons.wifiOff),
                description: const Text(
                  "Sorry, we couldn't save your answers. Check your "
                  'connection and try again.',
                ),
              ),
              const SizedBox(height: 8),
              OnboardingButton(
                label: 'Try again',
                onPressed: _saving ? null : _save,
              ),
            ],
          ),
        ),
    ],
  );

  /// The guided question canvas: a slim progress bar that stays put, and
  /// one question per screen sliding in under it.
  Widget _buildQuestions(BuildContext context) {
    final stepKey = _step == _Step.level
        ? 'level-${_answers.length}'
        : _step.name;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            OnboardingSpace.md,
            OnboardingSpace.sm,
            OnboardingSpace.md,
            0,
          ),
          child: OnboardingProgressBar(value: _progress),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: onboardingTransitionDuration,
            transitionBuilder: onboardingTransition,
            layoutBuilder: onboardingLayout,
            child: KeyedSubtree(
              key: ValueKey(stepKey),
              child: _buildStep(context),
            ),
          ),
        ),
      ],
    );
  }

  /// One question screen: Gatto's lines, the answers, and pinned actions.
  Widget _question({
    List<Widget> body = const [],
    List<Widget> actions = const [],
    bool showGatto = true,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              OnboardingSpace.md,
              OnboardingSpace.lg,
              OnboardingSpace.md,
              OnboardingSpace.md,
            ),
            children: [
              if (showGatto) GattoSays(lines: List.of(_lines)),
              if (body.isNotEmpty) ...[
                const SizedBox(height: OnboardingSpace.lg),
                ...body,
              ],
            ],
          ),
        ),
        if (actions.isNotEmpty) PinnedActions(children: actions),
      ],
    );
  }

  /// Option cards with a 12 pt gap.
  List<Widget> _cards(Iterable<Widget> cards) => [
    for (final c in cards)
      Padding(
        padding: const EdgeInsets.only(bottom: OnboardingSpace.xs + 4),
        child: c,
      ),
  ];

  Widget _selectedCount(int n, {int? max}) => Padding(
    padding: const EdgeInsets.only(bottom: OnboardingSpace.sm),
    child: Center(
      child: ShadBadge.outline(
        key: const ValueKey('onboarding-selected-count'),
        child: Text(
          n == 0
              ? (max == null ? 'Pick at least one' : 'Pick up to $max')
              : (max == null ? '$n selected' : '$n of $max selected'),
        ),
      ),
    ),
  );

  Widget _buildStep(BuildContext context) {
    switch (_step) {
      case _Step.name:
        return _question(
          body: [
            ShadInput(
              controller: _nameCtrl,
              autofocus: true,
              placeholder: const Text('Your name'),
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submitName(),
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontSize: 18),
              inputPadding: const EdgeInsets.symmetric(vertical: 10),
            ),
          ],
          actions: [
            OnboardingButton(
              label: 'Continue',
              onPressed: _nameCtrl.text.trim().isEmpty ? null : _submitName,
            ),
          ],
        );
      case _Step.path:
        return _question(
          body: _cards([
            for (final c in pathChoices)
              ChoiceCard.label(
                c.label,
                icon: c.id == 'trip'
                    ? LucideIcons.planeTakeoff
                    : LucideIcons.heart,
                onTap: () => _pickPath(c),
              ),
          ]),
        );
      case _Step.reason:
        return _question(
          body: _cards([
            for (final c in reasonChoices)
              ChoiceCard.label(c.label, onTap: () => _pickReason(c)),
          ]),
        );
      case _Step.cities:
        return _question(
          body: _cards([
            for (final c in cityChoices)
              ChoiceCard.label(
                c.label,
                icon: LucideIcons.mapPin,
                multiSelect: true,
                selected: _cities.contains(c.id),
                onTap: () => _toggleCity(c.id),
              ),
          ]),
          actions: [
            _selectedCount(_cities.length),
            OnboardingButton(
              label: 'Done',
              onPressed: _cities.isEmpty ? null : _citiesDone,
            ),
          ],
        );
      case _Step.tripDate:
        return _question(
          body: _cards([
            ChoiceCard(
              title: 'Pick a date',
              icon: LucideIcons.calendarDays,
              onTap: _pickTripDate,
            ),
            ChoiceCard(
              title: 'Not booked yet',
              icon: LucideIcons.calendarClock,
              onTap: () => _setTripDate(null, 'Not booked yet'),
            ),
          ]),
        );
      case _Step.fear:
        return _question(
          body: _cards([
            for (final c in fearChoices)
              ChoiceCard.label(c.label, onTap: () => _pickFear(c)),
          ]),
        );
      case _Step.interests:
        return _question(
          body: _cards([
            for (final c in interestChoices)
              ChoiceCard.label(
                c.label,
                multiSelect: true,
                selected: _interests.contains(c.id),
                onTap: () => _toggleInterest(c.id),
              ),
          ]),
          actions: [
            _selectedCount(_interests.length, max: maxInterests),
            OnboardingButton(
              label: 'Done',
              onPressed: _interests.isEmpty ? null : _interestsDone,
            ),
          ],
        );
      case _Step.selfLevel:
        return _question(
          body: _cards([
            for (final c in selfLevelChoices)
              ChoiceCard.label(c.label, onTap: () => _pickSelfLevel(c)),
          ]),
        );
      case _Step.level:
        return _buildLevelWord(context);
      case _Step.minutes:
        return _question(
          body: _cards([
            for (final m in minuteChoices)
              ChoiceCard.label(
                minuteLabel(m),
                icon: LucideIcons.timer,
                onTap: () => _pickMinutes(m),
              ),
          ]),
        );
      case _Step.reminder:
        return _question(
          body: _cards([
            for (final t in reminderChoices)
              ChoiceCard(
                title: t,
                subtitle: _reminderMoment[t],
                icon: _reminderIcon[t],
                onTap: () => _finishReminder(t),
              ),
            ChoiceCard(
              title: 'Pick a time',
              icon: LucideIcons.clock,
              onTap: _pickTime,
            ),
          ]),
        );
      case _Step.plan:
        return _question(
          body: [_TripRecap(rows: _tripRecapRows())],
          actions: [
            OnboardingButton(label: "Let's practise", onPressed: _planDone),
          ],
        );
      case _Step.micPriming:
        return _question(
          body: [const Center(child: _MicBadge())],
          actions: [
            OnboardingButton(
              label: 'Turn on microphone',
              icon: LucideIcons.mic,
              onPressed: _askingMic ? null : _allowMic,
            ),
            const SizedBox(height: OnboardingSpace.xs),
            OnboardingButton(
              label: "Can't talk right now",
              primary: false,
              onPressed: _askingMic ? null : () => _startCafe(voice: false),
            ),
          ],
        );
      case _Step.cafe:
      case _Step.win:
      case _Step.readiness:
      case _Step.reviewAsk:
        // Full-screen steps, built by _buildFullScreen.
        return const SizedBox.shrink();
    }
  }

  static const _reminderMoment = {
    '08:00': 'With your morning coffee',
    '12:30': 'Over lunch',
    '19:00': 'Before dinner',
    '21:00': 'Winding down',
  };

  static const _reminderIcon = {
    '08:00': LucideIcons.sunrise,
    '12:30': LucideIcons.sun,
    '19:00': LucideIcons.utensils,
    '21:00': LucideIcons.moon,
  };

  List<({IconData icon, String label, String value})> _tripRecapRows() => [
    (
      icon: LucideIcons.mapPin,
      label: 'Where',
      value: cityChoices
          .where((c) => _cities.contains(c.id))
          .map((c) => c.label)
          .join(', '),
    ),
    (icon: LucideIcons.calendarDays, label: 'When', value: _tripDateLabel),
    if (_fear != null)
      (
        icon: LucideIcons.target,
        label: 'Focus',
        value: fearChoices.firstWhere((c) => c.id == _fear).label,
      ),
    (icon: LucideIcons.timer, label: 'Daily', value: minuteLabel(_minutes)),
    (icon: LucideIcons.bell, label: 'Reminder', value: _reminder),
  ];

  /// One word at a time, like a flashcard, with two unmistakable answers.
  Widget _buildLevelWord(BuildContext context) {
    final theme = ShadTheme.of(context);
    final w = levelTestWords[_answers.length];
    void answer(bool known) {
      HapticFeedback.selectionClick();
      _answerWord(known);
    }

    return _question(
      showGatto: _answers.isEmpty,
      body: [
        Center(
          child: ShadBadge.outline(
            child: Text('${_answers.length + 1} / ${levelTestWords.length}'),
          ),
        ),
        const SizedBox(height: OnboardingSpace.sm),
        ShadCard(
          padding: const EdgeInsets.symmetric(
            vertical: OnboardingSpace.xl,
            horizontal: OnboardingSpace.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                w.word,
                key: const ValueKey('level-word'),
                textAlign: TextAlign.center,
                style: theme.textTheme.h1.copyWith(fontSize: 40),
              ),
              const SizedBox(height: OnboardingSpace.xs),
              Text(
                'Do you know this word?',
                textAlign: TextAlign.center,
                style: theme.textTheme.muted.copyWith(
                  color: theme.colorScheme.mutedForeground,
                ),
              ),
            ],
          ),
        ),
      ],
      actions: [
        Row(
          children: [
            Expanded(
              child: ShadButton.outline(
                height: 52,
                size: ShadButtonSize.lg,
                onPressed: () => answer(false),
                leading: const Icon(LucideIcons.x, size: 18),
                textStyle: const TextStyle(
                  fontFamily: onboardingBodyFont,
                  fontSize: 16,
                ),
                child: const Flexible(
                  child: Text('Not sure', overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
            const SizedBox(width: OnboardingSpace.sm - 4),
            Expanded(
              child: ShadButton(
                height: 52,
                size: ShadButtonSize.lg,
                onPressed: () => answer(true),
                leading: const Icon(LucideIcons.check, size: 18),
                textStyle: const TextStyle(
                  fontFamily: onboardingBodyFont,
                  fontSize: 16,
                ),
                child: const Flexible(
                  child: Text('I know it', overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The trip plan at a glance: one card, hairline rows.
class _TripRecap extends StatelessWidget {
  const _TripRecap({required this.rows});

  final List<({IconData icon, String label, String value})> rows;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return ShadCard(
      key: const ValueKey('onboarding-trip-recap'),
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const ShadSeparator.horizontal(margin: EdgeInsets.zero),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Icon(
                    rows[i].icon,
                    size: 18,
                    color: theme.colorScheme.mutedForeground,
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 76,
                    child: Text(
                      rows[i].label,
                      style: theme.textTheme.muted.copyWith(
                        color: theme.colorScheme.mutedForeground,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      rows[i].value,
                      textAlign: TextAlign.end,
                      style: theme.textTheme.small.copyWith(fontSize: 15),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A large, calm microphone mark for the priming screen.
class _MicBadge extends StatelessWidget {
  const _MicBadge();

  @override
  Widget build(BuildContext context) {
    final cs = ShadTheme.of(context).colorScheme;
    return Container(
      width: 104,
      height: 104,
      decoration: BoxDecoration(
        color: cs.muted,
        shape: BoxShape.circle,
        border: Border.all(color: cs.border),
      ),
      child: Icon(LucideIcons.mic, size: 40, color: cs.foreground),
    );
  }
}
