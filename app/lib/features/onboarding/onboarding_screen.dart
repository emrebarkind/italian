import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/region_palette.dart';
import '../../data/analytics.dart';
import '../../data/purchases.dart';
import '../../data/review_prompt.dart';
import '../paywall/paywall_attributes.dart';
import '../paywall/paywall_service.dart';
import '../../domain/progress/streak.dart';
import '../../domain/time/local_date.dart';
import '../../domain/user/trip_countdown.dart';
import '../../domain/user/user_profile.dart';
import '../gatto/gatto_avatar.dart';
import '../reminders/reminder_scheduler.dart';
import 'cafe_roleplay.dart';
import 'instant_win.dart';
import 'level_test.dart';
import 'onboarding_script.dart';

/// Both paths start with name and path. General: reason, interests, level,
/// minutes, reminder, finish. Trip: cities, tripDate, fear, level, minutes,
/// reminder, plan, micPriming, cafe, win (win saves and opens Today).
enum _Step {
  name,
  path,
  reason,
  cities,
  tripDate,
  fear,
  interests,
  level,
  minutes,
  reminder,
  plan,
  micPriming,
  cafe,
  win,
  finish,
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
  final _bubbles = <_Bubble>[_Bubble(greeting.text, fromGatto: true)];
  final _scroll = ScrollController();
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
  bool _voice = false;
  bool _askingMic = false;
  CafeResult? _cafe;
  Cefr _level = Cefr.a0;
  int _minutes = 10;
  String _reminder = '';
  bool _saving = false;
  bool _saveError = false;
  ({bool granted, String? timezone})? _reminderResult;

  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).onboardingStep(_Step.name.name);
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
    setState(change);
    ref.read(analyticsProvider).onboardingStep(_step.name);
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
      _say(askPath);
      _step = _Step.path;
    });
  }

  void _pickPath(Choice c) => _advance(() {
    _reply(c.label);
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
    _reply(
      cityChoices
          .where((c) => _cities.contains(c.id))
          .map((c) => c.label)
          .join(', '),
    );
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
    _reply(label);
    _say(askFear);
    _step = _Step.fear;
  });

  void _pickFear(Choice c) => _advance(() {
    _fear = c.id;
    _reply(c.label);
    _say(askLevel);
    _step = _Step.level;
  });

  void _pickReason(Choice c) => _advance(() {
    _reason = c.id;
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
    _say(askLevel);
    _step = _Step.level;
  });

  void _answerWord(bool known) {
    final w = levelTestWords[_answers.length];
    _answers.add((wordId: w.id, known: known, isPseudo: w.isPseudo));
    if (_answers.length < levelTestWords.length) {
      setState(() {});
      return;
    }
    _advance(() {
      _level = scoreLevelTest(_answers);
      _say(levelResult(_level));
      _say(askMinutes);
      _step = _Step.minutes;
    });
  }

  void _pickMinutes(int m) => _advance(() {
    _minutes = m;
    _reply('$m min');
    _say(askReminder);
    _step = _Step.reminder;
  });

  void _finishReminder(String hhmm) => _advance(() {
    _reminder = hhmm;
    _reply(hhmm);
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
    _step = _Step.finish;
  });

  void _planDone() => _advance(() {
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

  void _cafeFinished(CafeResult result) => _advance(() {
    _cafe = result;
    _step = _Step.win;
  });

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
  );

  Future<void> _winContinue() async {
    if (_saving) return;
    if (_paywallShown) return _save();
    _paywallShown = true;
    setState(() => _saving = true);
    final draft = _draftProfile();
    final wall = ref.read(paywallServiceProvider);
    final attributes = paywallAttributes(draft, ref.read(nowProvider)());
    ref.read(purchasesProvider).setTripDate(draft.tripDate);
    if (!_cafe!.timedOut) {
      try {
        await ref
            .read(reviewPromptProvider)
            .request()
            .timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
    if (!mounted) return;
    try {
      await wall.present('onboarding_win', attributes);
    } catch (_) {}
    if (!mounted) return;
    _saving = false;
    await _save(draft);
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
    try {
      await ref
          .read(userRepositoryProvider)
          .saveOnboarding(
            (draft ?? _draftProfile()).copyWith(timezone: reminder.timezone),
          );
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = true;
        });
      }
      return;
    }
    router.go('/today');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const ValueKey('screen-onboarding'),
      body: SafeArea(child: _buildBody(context)),
    );
  }

  Widget _buildBody(BuildContext context) {
    switch (_step) {
      case _Step.cafe:
        return CafeRoleplay(
          voice: _voice,
          intro: cafeIntro.text,
          onFinished: _cafeFinished,
        );
      case _Step.win:
        final cafe = _cafe!;
        return Column(
          children: [
            Expanded(
              child: InstantWin(
                phrases: cafe.phrases,
                completed: !cafe.timedOut,
                busy: _saving,
                onContinue: _winContinue,
              ),
            ),
            if (_saveError)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                child: _saveErrorText(context),
              ),
          ],
        );
      default:
        return _buildChat(context);
    }
  }

  Widget _saveErrorText(BuildContext context) => Text(
    "Sorry, we couldn't save your answers. Check your "
    'connection and try again.',
    key: const ValueKey('onboarding-save-error'),
    textAlign: TextAlign.center,
    style: TextStyle(color: Theme.of(context).colorScheme.error),
  );

  Widget _buildChat(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            itemCount: _bubbles.length,
            itemBuilder: (_, i) =>
                _BubbleRow(_bubbles[i], latestGatto: i == _lastGattoIndex),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: _buildInput(context),
        ),
      ],
    );
  }

  int get _lastGattoIndex => _bubbles.lastIndexWhere((b) => b.fromGatto);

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
                decoration: const InputDecoration(
                  hintText: 'Your name',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: _submitName, child: const Text('Send')),
          ],
        );
      case _Step.path:
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in pathChoices)
              ActionChip(label: Text(c.label), onPressed: () => _pickPath(c)),
          ],
        );
      case _Step.cities:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in cityChoices)
                  FilterChip(
                    label: Text(c.label),
                    selected: _cities.contains(c.id),
                    onSelected: (_) => _toggleCity(c.id),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _cities.isEmpty ? null : _citiesDone,
              child: const Text('Done'),
            ),
          ],
        );
      case _Step.tripDate:
        return Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _setTripDate(null, 'Not booked yet'),
                child: const Text('Not booked yet'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: _pickTripDate,
                child: const Text('Pick a date'),
              ),
            ),
          ],
        );
      case _Step.fear:
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in fearChoices)
              ActionChip(label: Text(c.label), onPressed: () => _pickFear(c)),
          ],
        );
      case _Step.plan:
        return SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _planDone,
            child: const Text("Let's practise"),
          ),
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
              onPressed: _askingMic ? null : () => _startCafe(voice: false),
              child: const Text("Can't talk right now"),
            ),
          ],
        );
      case _Step.cafe:
      case _Step.win:
        // Full-screen steps, built by _buildBody.
        return const SizedBox.shrink();
      case _Step.reason:
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in reasonChoices)
              ActionChip(label: Text(c.label), onPressed: () => _pickReason(c)),
          ],
        );
      case _Step.interests:
        return Column(
          mainAxisSize: MainAxisSize.min,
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
            const SizedBox(height: 12),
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
      case _Step.minutes:
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in minuteChoices)
              ActionChip(
                label: Text('$m min'),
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
      case _Step.finish:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_saveError)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _saveErrorText(context),
              ),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: const Text("Let's go"),
            ),
          ],
        );
    }
  }
}

class _BubbleRow extends StatelessWidget {
  const _BubbleRow(this.bubble, {required this.latestGatto});

  final _Bubble bubble;
  final bool latestGatto;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final g = bubble.fromGatto;
    final box = Flexible(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: g ? Colors.white : scheme.primaryContainer,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          bubble.text,
          style: const TextStyle(color: AppColors.ink, fontSize: 16),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: g ? MainAxisAlignment.start : MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: g
            ? [
                GattoAvatar(
                  mood: latestGatto ? GattoMood.talking : GattoMood.idle,
                  size: 36,
                  animate: latestGatto,
                ),
                const SizedBox(width: 8),
                box,
              ]
            : [box],
      ),
    );
  }
}
