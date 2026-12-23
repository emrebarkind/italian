import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../app/region_palette.dart';
import '../../data/analytics.dart';
import '../../domain/progress/streak.dart';
import '../../domain/user/user_profile.dart';
import '../giulia/giulia_avatar.dart';
import '../reminders/reminder_scheduler.dart';
import 'level_test.dart';
import 'onboarding_script.dart';

enum _Step { name, reason, interests, level, minutes, reminder, finish }

class _Bubble {
  const _Bubble(this.text, {required this.fromGiulia});
  final String text;
  final bool fromGiulia;
}

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _bubbles = <_Bubble>[_Bubble(greeting.text, fromGiulia: true)];
  final _scroll = ScrollController();
  final _nameCtrl = TextEditingController();
  final _interests = <String>[];
  final _answers = <({String wordId, bool known, bool isPseudo})>[];

  _Step _step = _Step.name;
  String _name = '';
  String _reason = '';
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
      _bubbles.add(_Bubble(line.text, fromGiulia: true));
  void _reply(String text) => _bubbles.add(_Bubble(text, fromGiulia: false));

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
      _say(askReason);
      _step = _Step.reason;
    });
  }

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
    _say(startRome);
    if (_level != Cefr.a0) _say(skipAhead);
    _step = _Step.finish;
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

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _saveError = false;
    });
    final router = GoRouter.of(context);
    // Ask for permission and schedule Giulia's reminders at the chosen time;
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
            UserProfile(
              name: _name,
              reason: _reason,
              interests: List.of(_interests),
              measuredLevel: _level.name,
              dailyMinutes: _minutes,
              reminderTime: _reminder,
              timezone: reminder.timezone ?? DateTime.now().timeZoneName,
              streak: const StreakState.initial(),
            ),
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
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                itemCount: _bubbles.length,
                itemBuilder: (_, i) => _BubbleRow(
                  _bubbles[i],
                  latestGiulia: i == _lastGiuliaIndex,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: _buildInput(context),
            ),
          ],
        ),
      ),
    );
  }

  int get _lastGiuliaIndex => _bubbles.lastIndexWhere((b) => b.fromGiulia);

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
                child: Text(
                  "Sorry, we couldn't save your answers. Check your "
                  'connection and try again.',
                  key: const ValueKey('onboarding-save-error'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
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
  const _BubbleRow(this.bubble, {required this.latestGiulia});

  final _Bubble bubble;
  final bool latestGiulia;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final g = bubble.fromGiulia;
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
                GiuliaAvatar(
                  mood: latestGiulia ? GiuliaMood.talking : GiuliaMood.idle,
                  size: 36,
                  animate: latestGiulia,
                ),
                const SizedBox(width: 8),
                box,
              ]
            : [box],
      ),
    );
  }
}
