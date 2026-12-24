import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../app/progress_retry.dart';
import '../../app/providers.dart';
import '../../data/analytics.dart';
import '../../data/user_repository.dart';
import '../../app/region_palette.dart';
import '../../domain/content/models.dart';
import '../../domain/progress/conversation_credit.dart';
import '../../domain/progress/daily_flow.dart';
import '../../domain/progress/day_unlock_policy.dart';
import '../../domain/progress/scene_access.dart';
import '../../domain/progress/streak.dart';
import '../../domain/speech/chat_hints.dart';
import '../../ui/gatto_bubble.dart';
import '../../ui/gatto_stage.dart';
import '../../ui/voice_dots.dart';
import '../gatto/gatto_mood.dart';
import '../../domain/progress/region_progress.dart';
import '../paywall/paywall_service.dart';
import '../paywall/paywall_attributes.dart';
import 'chat_api.dart';
import 'chat_transport.dart';

/// Leaves a conversation or its summary: back to the screen that opened it,
/// else to Speak.
void leaveChat(BuildContext context) =>
    context.canPop() ? context.pop() : context.go('/speak');

/// Voice (or typed) conversation with Gatto.
///
/// `daily` (`/day/:dayId/chat`): the day's scene, opened by its lesson.
/// `free` (`/chat`): open conversation, optionally about [focusWordId].
class ChatScreen extends ConsumerWidget {
  const ChatScreen({
    super.key,
    required this.mode,
    this.dayId,
    this.focusWordId,
  }) : assert(mode == ChatMode.free || dayId != null);

  final ChatMode mode;
  final String? dayId;
  final String? focusWordId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Widget body;
    if (mode == ChatMode.free) {
      body = _ChatView(mode: mode, focusWordId: focusWordId);
    } else {
      body = _daily(context, ref);
    }
    // No app bar: Gatto and the voice are the screen. A small button over
    // the stage leads back.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        key: const ValueKey('screen-chat'),
        body: Stack(
          children: [
            Positioned.fill(child: body),
            const Positioned(top: 0, left: 8, child: _BackButton()),
          ],
        ),
      ),
    );
  }

  Widget _daily(BuildContext context, WidgetRef ref) {
    final id = dayId!;
    final key = parseDayId(id);
    if (key == null) {
      return const Center(child: Text('This day does not exist.'));
    }
    return ref
        .watch(dayContentProvider(key))
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('We could not load this chat.'),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => ref.invalidate(dayContentProvider(key)),
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
          data: (day) {
            final progress = ref.watch(daysProgressProvider);
            if (!progress.hasValue) {
              return progress.hasError
                  ? ProgressRetry(
                      onRetry: () => ref.invalidate(daysProgressProvider),
                    )
                  : const Center(child: CircularProgressIndicator());
            }
            if (sceneAccess(progress.value?[id]) == SceneAccess.locked) {
              return _Locked(lesson: key.number, focusWordId: focusWordId);
            }
            final scenario = day.chat;
            if (scenario == null) {
              return const Center(child: Text('This chat is not ready yet.'));
            }
            return _ChatView(
              mode: mode,
              dayId: id,
              focusWordId: focusWordId,
              scenario: scenario,
              rule: day.notice?.rule,
              palette: RegionPalette.of(key.regionId),
            );
          },
        );
  }
}

class _Locked extends StatelessWidget {
  const _Locked({required this.lesson, this.focusWordId});

  /// The lesson that opens this scene.
  final int lesson;
  final String? focusWordId;

  @override
  Widget build(BuildContext context) {
    final word = focusWordId;
    return _Notice(
      text: 'Finish lesson $lesson to meet them.',
      textKey: const ValueKey('chat-locked'),
      actions: [
        if (word != null)
          (
            key: const ValueKey('chat-ask-word'),
            label: 'Ask Gatto about this word',
            onPressed: () => context.pushReplacement(
              '/chat?focusWordId=${Uri.encodeQueryComponent(word)}',
            ),
          ),
        (
          key: const ValueKey('chat-to-course'),
          label: 'Go to Course',
          onPressed: () => context.go('/course'),
        ),
      ],
    );
  }
}

/// The way back, over the stage: a 44 pt target in the top-left corner.
class _BackButton extends StatelessWidget {
  const _BackButton();

  @override
  Widget build(BuildContext context) => SafeArea(
    child: IconButton(
      key: const ValueKey('chat-close'),
      tooltip: 'Back',
      style: IconButton.styleFrom(
        minimumSize: const Size(44, 44),
        backgroundColor: Colors.black.withValues(alpha: 0.28),
        foregroundColor: Colors.white,
      ),
      onPressed: () => leaveChat(context),
      icon: const Icon(CupertinoIcons.chevron_down, size: 20),
    ),
  );
}

class _Message {
  _Message({required this.fromGatto, required this.text, this.translationEn});
  final bool fromGatto;
  final String text;

  /// The live correction of this learner line, if any.
  String? correction;

  /// From the transport, or fetched on the first "Translate" tap.
  String? translationEn;
  bool showTranslation = false;
  bool translating = false;
}

enum _Phase { starting, live, limit, error }

class _ChatView extends ConsumerStatefulWidget {
  const _ChatView({
    required this.mode,
    this.dayId,
    this.focusWordId,
    this.scenario,
    this.rule,
    this.palette = RegionPalette.rome,
  });

  final ChatMode mode;
  final String? dayId;
  final String? focusWordId;
  final ChatScenario? scenario;

  /// Today's grammar rule (the Notice rule), pinned during the chat.
  final String? rule;
  final RegionPalette palette;

  @override
  ConsumerState<_ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends ConsumerState<_ChatView> {
  final _messages = <_Message>[];

  /// The decision matrix asked to bring today's rule forward.
  bool _ruleHighlighted = false;

  /// Hands-free: Gatto listens after speaking; no button to hold.
  bool _handsFree = true;
  bool _autoListening = false;
  bool _autoHearing = false;
  bool _autoPaused = false;
  final _text = TextEditingController();
  final _scroll = ScrollController();
  _Phase _phase = _Phase.starting;
  ChatTransport? _transport;
  StreamSubscription<ChatEvent>? _sub;
  ChatSessionInfo? _session;

  /// The last session the server accepted a learner line in.
  String? _spokenSessionId;
  bool _voice = false;
  bool _keyboard = false;
  bool _failed = false;
  bool _ended = false;
  bool _restarting = false;
  DateTime? _liveSince;

  /// Learner lines the server accepted, spoken or typed. Continuing by
  /// typing after a drop is the same conversation, so they add up.
  int _learnerTurns = 0;
  bool _endedByDirector = false;
  bool _credited = false;

  // Taken up front: a conversation is also credited from [dispose], where
  // `ref` is gone.
  late final UserRepository _repo;
  late final FlowTracker _tracker;
  late final DateTime Function() _now;
  late final ProviderSubscription<AsyncValue<Map<String, DayProgress>>>
  _progress;
  String? _limitMessage;
  String? _hint;

  /// Each hint tap on the same phrase shows more of it (key word, start,
  /// full); it starts again when the learner speaks.
  final _hints = HintLadder();

  /// Indexes of today's target phrases the learner has said.
  Set<int> _said = const {};
  GattoMood _mood = GattoMood.thinking;
  Timer? _moodTimer;
  Timer? _callTimer;
  Timer? _idleTimer;
  int? _countdown;
  String? _endReason;
  int? _micPointer;

  @override
  void initState() {
    super.initState();
    _repo = ref.read(userRepositoryProvider);
    _tracker = ref.read(flowTrackerProvider);
    _now = ref.read(nowProvider);
    _progress = ref.listenManual(daysProgressProvider, (_, _) {});
    unawaited(_begin(preferVoice: true));
  }

  @override
  void dispose() {
    _cancelTimers();
    unawaited(_sub?.cancel());
    // Back, a swipe or any other way out counts the same as End.
    _creditConversation();
    // Leaving mid-call hangs up.
    if (!_ended && _endReason == null && _session != null) {
      unawaited(_transport?.end());
    }
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _begin({required bool preferVoice}) async {
    setState(() {
      _phase = _Phase.starting;
      _mood = GattoMood.thinking;
    });
    final voice =
        preferVoice && await ref.read(micPermissionProvider).request();
    final ChatSessionInfo info;
    try {
      info = await ref
          .read(chatApiProvider)
          .createSession(
            mode: widget.mode,
            dayId: widget.dayId,
            focusWordId: widget.focusWordId,
            // Set after a drop: the server only joins a session the learner
            // spoke in, so one dropped before that is passed over.
            continuesSessionId: _spokenSessionId ?? _session?.sessionId,
          );
    } on ChatLimitReached catch (e) {
      if (mounted && widget.mode == ChatMode.free) {
        final profile = ref.read(profileProvider).value;
        try {
          await ref
              .read(paywallServiceProvider)
              .present(
                'free_chat_limit',
                profile == null ? {} : paywallAttributes(profile),
              );
        } catch (_) {}
      }
      if (mounted) {
        setState(() {
          _limitMessage = e.message;
          _phase = _Phase.limit;
        });
      }
      return;
    } catch (_) {
      if (mounted) setState(() => _phase = _Phase.error);
      return;
    }
    if (!mounted) return;
    final transport = ref.read(chatTransportFactoryProvider)();
    setState(() {
      _session = info;
      _endReason = null;
      _countdown = info.maxCallSeconds <= 30 ? info.maxCallSeconds : null;
      _transport = transport;
      _voice = voice;
      _keyboard = !voice;
      _failed = false;
      _phase = _Phase.live;
      _mood = GattoMood.listening;
    });
    _liveSince ??= ref.read(nowProvider)();
    _sub = transport.start(info.withVoice(voice)).listen(_onEvent);
    if (voice && _handsFree) unawaited(transport.setHandsFree(true));
    _callTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final remaining = info.maxCallSeconds - timer.tick;
      if (remaining <= 0) {
        unawaited(_end('timeout'));
      } else if (remaining <= 30) {
        setState(() => _countdown = remaining);
      }
    });
    _resetIdleTimer();
  }

  void _cancelTimers() {
    _callTimer?.cancel();
    _idleTimer?.cancel();
    _moodTimer?.cancel();
    _countdown = null;
  }

  void _resetIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = Timer(const Duration(seconds: 45), () {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              GattoPortrait(size: 36),
              SizedBox(width: 8),
              Expanded(child: Text("Still there? Let's stop here.")),
            ],
          ),
        ),
      );
      unawaited(_end('idle'));
    });
  }

  void _releaseMic() {
    if (_micPointer == null) return;
    setState(() => _micPointer = null);
    unawaited(_transport?.setMicMuted(true));
  }

  void _onEvent(ChatEvent e) {
    if (!mounted) return;
    switch (e) {
      case GattoSpeaking(:final text, :final translationEn):
        setState(() {
          _messages.add(
            _Message(fromGatto: true, text: text, translationEn: translationEn),
          );
          _mood = GattoMood.talking;
        });
        _moodTimer?.cancel();
        final words = text.split(RegExp(r'\s+')).length;
        _moodTimer = Timer(
          Duration(milliseconds: (words * 400).clamp(1500, 8000)),
          () {
            if (mounted) setState(() => _mood = GattoMood.listening);
          },
        );
        _scrollToEnd();
      case UserTranscript(:final text):
        if (_endReason == null) _resetIdleTimer();
        _moodTimer?.cancel();
        _hints.reset();
        setState(() {
          _messages.add(_Message(fromGatto: false, text: text));
          _learnerTurns++;
          _spokenSessionId = _session?.sessionId;
          _mood = GattoMood.thinking;
          _hint = null;
          _said = {
            ..._said,
            ...matchedTargets([text], _phrases),
          };
        });
        _scrollToEnd();
      case LiveCorrection(:final label, :final showRuleCard):
        setState(() {
          final last = _messages.lastWhere(
            (m) => !m.fromGatto,
            orElse: () => _Message(fromGatto: false, text: ''),
          );
          last.correction = label;
          if (showRuleCard) _ruleHighlighted = true;
        });
      case HandsFreeState(:final listening, :final hearing, :final paused):
        setState(() {
          _autoListening = listening;
          _autoHearing = hearing;
          _autoPaused = paused;
          if (hearing) _mood = GattoMood.listening;
        });
        if (hearing && _endReason == null) _resetIdleTimer();
      case DirectorEnded():
        _endedByDirector = true;
      case Ended(:final sessionId):
        _finish(sessionId);
      case Failed():
        _cancelTimers();
        setState(() {
          _micPointer = null;
          _endReason = null;
          _failed = true;
          _mood = GattoMood.idle;
        });
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  void _finish(String sessionId) {
    if (_ended) return;
    _ended = true;
    _cancelTimers();
    final since = _liveSince;
    final seconds = since == null
        ? 0
        : ref.read(nowProvider)().difference(since).inSeconds;
    ref
        .read(analyticsProvider)
        .chatEnd(
          widget.mode.name,
          seconds < 0 ? 0 : seconds,
          _endReason ?? 'gatto',
        );
    _creditConversation();
    context.pushReplacement('/chat/summary/$sessionId');
  }

  /// Counts the finished conversation once, whichever way it ended: the
  /// scene as played and the day in the streak. Best effort, and nothing
  /// waits for it.
  void _creditConversation() {
    if (_credited) return;
    _credited = true;
    final endedAt = _now();
    unawaited(_markScenePlayed());
    unawaited(_keepStreak(endedAt));
  }

  /// Scenes only. Playing one again is a replay: nothing new to store.
  Future<void> _markScenePlayed() async {
    final dayId = widget.dayId;
    if (widget.mode != ChatMode.daily || dayId == null) return;
    if (!sceneCountsAsPlayed(
      endedByDirector: _endedByDirector,
      learnerTurns: _learnerTurns,
    )) {
      return;
    }
    final before = _progress.read().value?[dayId];
    if (sceneAccess(before) == SceneAccess.played) return;
    try {
      _tracker.stepCompleted(dayId, FlowStep.use);
      await _repo.markStepDone(dayId, FlowStep.use);
    } catch (_) {
      // The scene stays new; the learner can play it again.
    }
  }

  static bool _lessonToPlay(Map<String, DayProgress> days, DateTime now) =>
      hasLessonToPlay(
        regionAvailability(regionId: 'rome', progress: days, now: now),
      );

  Future<void> _keepStreak(DateTime endedAt) async {
    final progress = _progress.read();
    final days = progress.value;
    // Unknown progress: there may be a lesson to play, so do not guess.
    if (days == null || progress.hasError) return;
    if (!conversationKeepsStreak(
      learnerTurns: _learnerTurns,
      lessonToPlay: _lessonToPlay(days, endedAt),
    )) {
      return;
    }
    try {
      final profile = await _repo.watchProfile().first;
      if (profile == null) return;
      final updated = recordActivity(profile.streak, endedAt);
      if (updated != profile.streak) {
        await _repo.saveProfile(profile.copyWith(streak: updated));
      }
    } catch (_) {
      // The streak is a bonus here; the conversation is over either way.
    }
  }

  Future<void> _end([String reason = 'user']) async {
    if (_ended || _endReason != null) return;
    _endReason = reason;
    _cancelTimers();
    _releaseMic();
    final t = _transport;
    if (t == null || _failed) {
      final s = _session;
      if (s != null) {
        _finish(s.sessionId);
      } else {
        leaveChat(context);
      }
      return;
    }
    await t.end();
  }

  Future<void> _continueByTyping() async {
    if (_restarting) return;
    setState(() => _restarting = true);
    unawaited(_sub?.cancel());
    _sub = null;
    try {
      await _begin(preferVoice: false);
    } finally {
      if (mounted) setState(() => _restarting = false);
    }
  }

  Future<void> _translate(int index) async {
    final m = _messages[index];
    if (m.translationEn != null) {
      setState(() => m.showTranslation = !m.showTranslation);
      return;
    }
    final session = _session;
    if (session == null || m.translating) return;
    setState(() => m.translating = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final t = await ref
          .read(chatApiProvider)
          .translateLine(sessionId: session.sessionId, text: m.text);
      if (!mounted) return;
      setState(() {
        m.translationEn = t;
        m.showTranslation = true;
      });
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Translation unavailable right now.')),
      );
    } finally {
      if (mounted) setState(() => m.translating = false);
    }
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    final t = _transport;
    if (text.isEmpty || t == null) return;
    _text.clear();
    // Typing counts as activity even if the transport does not echo it back
    // as a UserTranscript.
    if (_endReason == null) _resetIdleTimer();
    await t.sendText(text);
  }

  List<String> get _phrases => widget.scenario?.targetPhrases ?? const [];

  void _showHint() {
    final next = nextUnsaid(_phrases, _said);
    setState(
      () => _hint = next == null
          ? "You've used all of today's phrases. Bravo!"
          : _hints.next(next),
    );
  }

  Future<void> _report(int index) async {
    final session = _session;
    if (session == null) return;
    final choice = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.paper,
      builder: (sheet) => SafeArea(
        child: ListTile(
          leading: const Icon(Icons.flag_outlined),
          title: const Text('Report this reply'),
          subtitle: const Text('Something wrong or inappropriate'),
          onTap: () => Navigator.of(sheet).pop(true),
        ),
      ),
    );
    if (choice != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(chatApiProvider)
          .flagMessage(
            sessionId: session.sessionId,
            messageIndex: index,
            text: _messages[index].text,
          );
      ref.read(analyticsProvider).chatFlag();
      messenger.showSnackBar(
        const SnackBar(content: Text('Thanks, an editor will review it.')),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not send the report. Try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    switch (_phase) {
      case _Phase.limit:
        return _limit();
      case _Phase.error:
        return _Notice(
          key: const ValueKey('chat-error'),
          text:
              "Gatto can't take calls right now \u2014 please try again "
              'later or continue by typing.',
          actions: [
            (
              key: const ValueKey('chat-retry'),
              label: 'Try again',
              onPressed: () => _begin(preferVoice: true),
            ),
            (
              key: const ValueKey('chat-type'),
              label: 'Continue by typing',
              onPressed: () => _begin(preferVoice: false),
            ),
          ],
        );
      case _Phase.starting:
      case _Phase.live:
        return _live(context);
    }
  }

  /// A daily limit: Gatto suggests the other kind of conversation. Nothing
  /// is marked as played.
  Widget _limit() {
    const key = ValueKey('chat-limit');
    final back = (
      key: const ValueKey('chat-back'),
      label: 'Back',
      onPressed: () => leaveChat(context),
    );
    if (widget.mode == ChatMode.daily) {
      return _Notice(
        key: key,
        // The server's line already suggests Gatto.
        text:
            _limitMessage ??
            "You've played this a lot today. "
                'Talk with Gatto, or come back tomorrow.',
        actions: [
          (
            key: const ValueKey('chat-talk-with-gatto'),
            label: 'Talk with Gatto',
            onPressed: () => context.pushReplacement('/chat'),
          ),
          back,
        ],
      );
    }
    final used = _limitMessage ?? "Today's free chat minutes are used up.";
    // Only a scene not played yet: replays have a daily limit of their own,
    // so promising one could send the learner from limit to limit.
    final scenes = ref.watch(courseScenesProvider).value ?? const [];
    if (scenes.any((s) => s.access == SceneAccess.fresh)) {
      return _Notice(
        key: key,
        text: '$used Your scenes in the neighbourhood are still open.',
        actions: [
          (
            key: const ValueKey('chat-see-scenes'),
            label: 'See the scenes',
            onPressed: () => context.go('/speak'),
          ),
        ],
      );
    }
    final days = ref.watch(daysProgressProvider).value;
    final lesson = days != null && _lessonToPlay(days, _now());
    return _Notice(
      key: key,
      text: lesson
          ? '$used Come back tomorrow, or go on with your lesson.'
          : '$used Come back tomorrow and we can talk again.',
      actions: [
        if (lesson)
          (
            key: const ValueKey('chat-to-course'),
            label: 'Go to Course',
            onPressed: () => context.go('/course'),
          ),
        back,
      ],
    );
  }

  VoiceState get _voiceState => switch (_mood) {
    GattoMood.talking => VoiceState.speaking,
    GattoMood.listening => VoiceState.listening,
    GattoMood.thinking => VoiceState.thinking,
    _ => VoiceState.idle,
  };

  Widget _live(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = GattoColors.of(context);
    final scenario = widget.scenario;
    final starting = _phase == _Phase.starting;
    return LayoutBuilder(
      builder: (context, box) => Column(
        children: [
          // Gatto and the voice are the centre of the call.
          SizedBox(
            height: (box.maxHeight * 0.36).clamp(170.0, 340.0),
            child: GattoStage(
              mood: _mood,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
                  child: Column(
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: SizedBox(
                          height: 32,
                          child: _countdown == null
                              ? null
                              : Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: c.danger,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Text(
                                    '0:${_countdown.toString().padLeft(2, '0')}',
                                    key: const ValueKey('chat-countdown'),
                                    style: const TextStyle(
                                      fontFamily: gattoDisplayFont,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                      const Spacer(),
                      if (starting)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            'Calling Gatto…',
                            style: text.bodyMedium?.copyWith(
                              color: c.onStage,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      VoiceDots(state: _voiceState, size: 12),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (scenario != null)
            Container(
              margin: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(GattoRadius.control),
              ),
              child: Row(
                children: [
                  Icon(CupertinoIcons.flag_fill, size: 18, color: c.action),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Your task: ${scenario.userTask}',
                          style: text.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (_phrases.isNotEmpty) ...[
                          const SizedBox(height: GattoSpace.sm),
                          // Only a counter up front; a phrase appears, ticked,
                          // once the learner has said it (the fading hint
                          // keeps the rest hidden).
                          Text(
                            '${_said.length}/${_phrases.length} phrases used',
                            key: const ValueKey('chat-target-count'),
                            style: text.bodySmall,
                          ),
                          if (_said.isNotEmpty) ...[
                            const SizedBox(height: GattoSpace.xs),
                            Wrap(
                              spacing: GattoSpace.md,
                              runSpacing: GattoSpace.xs,
                              children: [
                                for (var i = 0; i < _phrases.length; i++)
                                  if (_said.contains(i))
                                    _TargetPhrase(
                                      key: ValueKey('chat-target-$i'),
                                      index: i,
                                      phrase: _phrases[i],
                                      said: true,
                                    ),
                              ],
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (widget.rule case final rule?)
            Container(
              key: const ValueKey('chat-rule-card'),
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _ruleHighlighted ? widget.palette.accentSoft : null,
                border: Border.all(
                  color: _ruleHighlighted
                      ? widget.palette.accent
                      : widget.palette.accentSoft,
                  width: _ruleHighlighted ? 2 : 1,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.push_pin_outlined, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text("Today's rule: $rule", style: text.bodySmall),
                  ),
                ],
              ),
            ),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              itemCount: _messages.length,
              itemBuilder: (_, i) => _Bubble(
                message: _messages[i],
                palette: widget.palette,
                onTranslate: () => _translate(i),
                onLongPress: _messages[i].fromGatto ? () => _report(i) : null,
              ),
            ),
          ),
          if (_failed && !_restarting)
            _Banner(
              text: 'The call dropped.',
              action: 'Continue by typing',
              onAction: _continueByTyping,
            ),
          if (_hint != null)
            _Banner(
              key: const ValueKey('chat-hint-text'),
              text: _hint!,
              action: 'OK',
              onAction: () => setState(() => _hint = null),
            ),
          if (_keyboard && !_failed && !starting) _inputField(),
          SafeArea(top: false, child: _controls(starting)),
        ],
      ),
    );
  }

  Widget _inputField() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 4, 12, 0),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            key: const ValueKey('chat-text-field'),
            controller: _text,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
            decoration: const InputDecoration(
              hintText: 'Type in Italian (or English)',
            ),
          ),
        ),
        IconButton(
          key: const ValueKey('chat-send'),
          tooltip: 'Send',
          onPressed: _send,
          icon: const Icon(CupertinoIcons.arrow_up_circle_fill, size: 34),
        ),
      ],
    ),
  );

  Widget _controls(bool starting) {
    final c = GattoColors.of(context);
    final round = IconButton.styleFrom(
      minimumSize: const Size(52, 52),
      backgroundColor: c.surface,
      foregroundColor: c.text,
      disabledBackgroundColor: c.surface,
    );
    final held = _micPointer != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            key: const ValueKey('chat-end'),
            tooltip: 'End chat',
            style: IconButton.styleFrom(
              minimumSize: const Size(52, 52),
              backgroundColor: c.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: _end,
            icon: const Icon(CupertinoIcons.phone_down_fill, size: 22),
          ),
          const SizedBox(width: 12),
          if (_voice && !_keyboard && !_failed && !starting && _handsFree) ...[
            Expanded(
              child: Semantics(
                button: _autoPaused,
                child: GestureDetector(
                  key: const ValueKey('chat-hands-free-status'),
                  onTap: _autoPaused
                      ? () => unawaited(_transport?.setHandsFree(true))
                      : null,
                  child: AnimatedContainer(
                    duration: GattoMotion.quick,
                    height: 56,
                    decoration: BoxDecoration(
                      color: _autoPaused
                          ? c.action
                          : _autoHearing
                          ? c.accent
                          : c.surface,
                      borderRadius: BorderRadius.circular(GattoRadius.control),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _autoPaused
                              ? CupertinoIcons.mic
                              : _autoHearing
                              ? CupertinoIcons.waveform
                              : CupertinoIcons.ear,
                          size: 20,
                          color: _autoPaused
                              ? c.onAction
                              : _autoHearing
                              ? c.onAccent
                              : c.text,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _autoPaused
                                ? 'Tap to talk'
                                : _autoHearing
                                ? "I'm listening…"
                                : _autoListening
                                ? 'Your turn, speak'
                                : 'Gatto is talking…',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: gattoDisplayFont,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: _autoPaused
                                  ? c.onAction
                                  : _autoHearing
                                  ? c.onAccent
                                  : c.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          if (_voice && !_keyboard && !_failed && !starting && !_handsFree) ...[
            Expanded(
              child: Listener(
                onPointerDown: (event) {
                  if (_micPointer != null || _endReason != null || _ended) {
                    return;
                  }
                  HapticFeedback.lightImpact();
                  setState(() => _micPointer = event.pointer);
                  unawaited(_transport?.setMicMuted(false));
                },
                onPointerUp: (event) {
                  if (_micPointer == event.pointer) _releaseMic();
                },
                onPointerCancel: (event) {
                  if (_micPointer == event.pointer) _releaseMic();
                },
                child: AnimatedScale(
                  scale: held ? 0.97 : 1,
                  duration: GattoMotion.quick,
                  curve: GattoMotion.spring,
                  child: AnimatedContainer(
                    duration: GattoMotion.quick,
                    height: 56,
                    decoration: BoxDecoration(
                      color: held ? c.accent : c.action,
                      borderRadius: BorderRadius.circular(GattoRadius.control),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          held
                              ? CupertinoIcons.waveform
                              : CupertinoIcons.mic_fill,
                          size: 20,
                          color: held ? c.onAccent : c.onAction,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Hold to speak',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: gattoDisplayFont,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: held ? c.onAccent : c.onAction,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          if (_voice && !_keyboard && !starting) ...[
            IconButton(
              key: const ValueKey('chat-hands-free'),
              style: round,
              tooltip: _handsFree ? 'Hold to speak instead' : 'Hands-free',
              onPressed: () {
                final on = !_handsFree;
                setState(() {
                  _handsFree = on;
                  _autoListening = false;
                  _autoHearing = false;
                  _autoPaused = false;
                });
                unawaited(_transport?.setHandsFree(on));
              },
              icon: Icon(
                _handsFree ? CupertinoIcons.hand_raised : CupertinoIcons.ear,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
          ],
          IconButton(
            key: const ValueKey('chat-input-toggle'),
            style: round,
            tooltip: _keyboard
                ? (_voice ? 'Speak' : 'Microphone is off')
                : 'Type instead',
            onPressed: starting || (!_voice && _keyboard)
                ? null
                : () {
                    _releaseMic();
                    setState(() => _keyboard = !_keyboard);
                  },
            icon: Icon(
              _keyboard ? CupertinoIcons.mic : CupertinoIcons.keyboard,
              size: 22,
            ),
          ),
          if (_phrases.isNotEmpty) ...[
            const SizedBox(width: 12),
            IconButton(
              key: const ValueKey('chat-hint'),
              style: round,
              tooltip: 'Hint',
              onPressed: starting ? null : _showHint,
              icon: const Icon(CupertinoIcons.lightbulb, size: 22),
            ),
          ],
        ],
      ),
    );
  }
}

/// One of today's target phrases on the task card, ticked once said.
class _TargetPhrase extends StatelessWidget {
  const _TargetPhrase({
    super.key,
    required this.index,
    required this.phrase,
    required this.said,
  });

  final int index;
  final String phrase;
  final bool said;

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    return Semantics(
      label: said ? '$phrase, said' : phrase,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (said)
            Icon(
              CupertinoIcons.checkmark_circle_fill,
              key: ValueKey('chat-target-tick-$index'),
              size: 16,
              color: c.success,
            )
          else
            Icon(CupertinoIcons.circle, size: 16, color: c.textMuted),
          const SizedBox(width: GattoSpace.xs),
          Text(
            phrase,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: c.text),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.palette,
    required this.onTranslate,
    required this.onLongPress,
  });

  final _Message message;
  final RegionPalette palette;
  final VoidCallback onTranslate;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final g = message.fromGatto;
    final c = GattoColors.of(context);
    final translation = message.translationEn;
    return Align(
      alignment: g ? Alignment.centerLeft : Alignment.centerRight,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 320),
          margin: const EdgeInsets.symmetric(vertical: 5),
          child: GattoBubble(
            kind: g ? GattoBubbleKind.gatto : GattoBubbleKind.learner,
            padding: EdgeInsets.fromLTRB(16, 12, 16, g ? 0 : 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message.text,
                  style: const TextStyle(fontSize: 17, height: 1.35),
                ),
                if (g) ...[
                  if (message.showTranslation && translation != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        translation,
                        style: TextStyle(fontSize: 15, color: c.textMuted),
                      ),
                    ),
                  // A full 44 pt target, even though the label is small.
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(44, 44),
                      alignment: Alignment.centerLeft,
                      textStyle: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: message.translating ? null : onTranslate,
                    child: Text(
                      message.translating
                          ? 'Translating…'
                          : message.showTranslation
                          ? 'Hide translation'
                          : 'Translate',
                    ),
                  ),
                ] else if (message.correction case final fix?)
                  Padding(
                    key: const ValueKey('chat-live-correction'),
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      fix,
                      style: const TextStyle(
                        fontSize: 15,
                        fontStyle: FontStyle.italic,
                      ),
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

class _Banner extends StatelessWidget {
  const _Banner({
    super.key,
    required this.text,
    required this.action,
    required this.onAction,
  });

  final String text;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 4, 20, 4),
      padding: const EdgeInsets.fromLTRB(16, 2, 6, 2),
      decoration: BoxDecoration(
        color: c.accent,
        borderRadius: BorderRadius.circular(GattoRadius.control),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: c.onAccent, fontWeight: FontWeight.w600),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: c.onAccent),
            onPressed: onAction,
            child: Text(action),
          ),
        ],
      ),
    );
  }
}

typedef _NoticeAction = ({Key key, String label, VoidCallback onPressed});

/// A moment with no call: Gatto on the stage says what is going on, with
/// the ways forward under it.
class _Notice extends StatelessWidget {
  const _Notice({
    super.key,
    required this.text,
    required this.actions,
    this.textKey,
  });

  final String text;
  final Key? textKey;

  /// The first is the primary (filled) button.
  final List<_NoticeAction> actions;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      SliverFillRemaining(
        hasScrollBody: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The stage takes the free space; with large text the screen scrolls
            // instead of losing Gatto.
            const Expanded(
              child: Stack(
                children: [
                  Positioned.fill(child: GattoStage(mood: GattoMood.thinking)),
                  SizedBox(height: 160),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                24,
                20,
                16 + MediaQuery.paddingOf(context).bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    text,
                    key: textKey,
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(height: 1.3),
                  ),
                  const SizedBox(height: 20),
                  for (final (i, a) in actions.indexed) ...[
                    if (i > 0) const SizedBox(height: 8),
                    if (i == 0)
                      FilledButton(
                        key: a.key,
                        onPressed: a.onPressed,
                        child: Text(a.label),
                      )
                    else
                      OutlinedButton(
                        key: a.key,
                        onPressed: a.onPressed,
                        child: Text(a.label),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  );
}
