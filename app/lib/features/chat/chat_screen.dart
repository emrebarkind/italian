import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/progress_retry.dart';
import '../../app/providers.dart';
import '../../data/analytics.dart';
import '../../app/region_palette.dart';
import '../../domain/content/models.dart';
import '../../domain/progress/daily_flow.dart';
import '../gatto/gatto_avatar.dart';
import '../journey/journey_progress.dart';
import '../paywall/paywall_service.dart';
import '../paywall/paywall_attributes.dart';
import 'chat_api.dart';
import 'chat_transport.dart';

/// Voice (or typed) conversation with Gatto.
///
/// `daily` (`/day/:dayId/chat`): the day's scene, unlocked after the story.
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
    return Scaffold(
      key: const ValueKey('screen-chat'),
      appBar: AppBar(title: const Text('Gatto')),
      body: body,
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
            final done = progress.value?[id]?.doneSteps ?? const <FlowStep>{};
            if (!isStepUnlocked(
              FlowStep.use,
              done,
              steps: stepsFor(hasNotice: day.notice != null),
            )) {
              return _Locked(focusWordId: focusWordId);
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
  const _Locked({this.focusWordId});

  final String? focusWordId;

  @override
  Widget build(BuildContext context) {
    final word = focusWordId;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Finish the story first to unlock this chat.',
              key: ValueKey('chat-locked'),
              textAlign: TextAlign.center,
            ),
            if (word != null) ...[
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () => context.pushReplacement(
                  '/chat?focusWordId=${Uri.encodeQueryComponent(word)}',
                ),
                child: const Text('Ask Gatto about this word'),
              ),
            ],
          ],
        ),
      ),
    );
  }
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
  bool _voice = false;
  bool _keyboard = false;
  bool _failed = false;
  bool _ended = false;
  bool _restarting = false;
  DateTime? _liveSince;

  /// The learner said or typed something in the current session.
  bool _userSpoke = false;
  String? _limitMessage;
  String? _hint;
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
    unawaited(_begin(preferVoice: true));
  }

  @override
  void dispose() {
    _cancelTimers();
    unawaited(_sub?.cancel());
    // Leaving mid-call hangs up; it does not count as finishing the step.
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
      _userSpoke = false;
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
              GattoAvatar(mood: GattoMood.idle, size: 36, animate: false),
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
        setState(() {
          _messages.add(_Message(fromGatto: false, text: text));
          _userSpoke = true;
          _mood = GattoMood.thinking;
          _hint = null;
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

  void _finish(String sessionId, {bool markDone = true}) {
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
    if (markDone) {
      // Ending the conversation completes the step; the summary may follow.
      _markChatStepDone();
    }
    context.pushReplacement('/chat/summary/$sessionId');
  }

  /// Daily mode only: completes the day's chat step (idempotent).
  void _markChatStepDone() {
    final dayId = widget.dayId;
    if (widget.mode != ChatMode.daily || dayId == null) return;
    unawaited(
      ref.read(userRepositoryProvider).markStepDone(dayId, FlowStep.use),
    );
    final alreadyDone =
        ref
            .read(daysProgressProvider)
            .value?[dayId]
            ?.doneSteps
            .contains(FlowStep.use) ??
        false;
    if (!alreadyDone) {
      ref.read(flowTrackerProvider).stepCompleted(dayId, FlowStep.use);
    }
  }

  /// When Gatto cannot be reached (or the replay cap is hit) the learner can
  /// still complete the day: mark the chat step done and go back to Today.
  void _finishStepWithoutChat() {
    if (_ended) return;
    _ended = true;
    _markChatStepDone();
    context.go('/today');
  }

  bool get _daily => widget.mode == ChatMode.daily && widget.dayId != null;

  Future<void> _end([String reason = 'user']) async {
    if (_ended || _endReason != null) return;
    _endReason = reason;
    _cancelTimers();
    _releaseMic();
    final t = _transport;
    if (t == null || _failed) {
      final s = _session;
      if (s != null) {
        // A dropped call where the learner said nothing does not complete
        // the step (they can still continue by typing).
        _finish(s.sessionId, markDone: !_failed || _userSpoke);
      } else if (context.canPop()) {
        context.pop();
      } else {
        context.go('/today');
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

  static String _norm(String s) => s
      .toLowerCase()
      .replaceAll('...', ' ')
      .replaceAll('…', ' ')
      .replaceAll(RegExp(r"[^\p{L}\p{N}' ]", unicode: true), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  List<String> get _phrases => widget.scenario?.targetPhrases ?? const [];

  void _showHint() {
    final said = _messages
        .where((m) => !m.fromGatto)
        .map((m) => _norm(m.text))
        .join(' | ');
    final next = _phrases.where((p) {
      final core = _norm(p);
      return core.isNotEmpty && !said.contains(core);
    }).firstOrNull;
    setState(
      () => _hint = next == null
          ? "You've used all of today's phrases. Bravo!"
          : 'Try saying: $next',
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
        return _Notice(
          key: const ValueKey('chat-limit'),
          text:
              _limitMessage ??
              "You've used today's free chat minutes. Come back tomorrow, "
                  "or keep going with today's lesson.",
          actions: [
            if (_daily)
              _finishStepAction
            else
              (
                key: const ValueKey('chat-back'),
                label: 'Back',
                onPressed: () =>
                    context.canPop() ? context.pop() : context.go('/today'),
              ),
          ],
        );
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
            if (_daily) _finishStepAction,
          ],
        );
      case _Phase.starting:
      case _Phase.live:
        return _live(context);
    }
  }

  _NoticeAction get _finishStepAction => (
    key: const ValueKey('chat-finish-step'),
    label: 'Finish this step',
    onPressed: _finishStepWithoutChat,
  );

  Widget _live(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scenario = widget.scenario;
    final starting = _phase == _Phase.starting;
    return SafeArea(
      top: false,
      child: Column(
        children: [
          const SizedBox(height: 8),
          GattoAvatar(mood: _mood, size: 96),
          if (_countdown case final seconds?)
            Text(
              '0:${seconds.toString().padLeft(2, '0')}',
              key: const ValueKey('chat-countdown'),
              style: text.titleMedium,
            ),
          if (starting)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Calling Gatto…', style: text.bodyMedium),
            ),
          if (scenario != null)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: widget.palette.accentSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.flag_circle_outlined),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Your task: ${scenario.userTask}',
                      style: text.bodyMedium,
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
              padding: const EdgeInsets.all(16),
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
          _controls(starting),
        ],
      ),
    );
  }

  Widget _inputField() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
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
          icon: const Icon(Icons.send),
        ),
      ],
    ),
  );

  Widget _controls(bool starting) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton.filled(
          key: const ValueKey('chat-end'),
          tooltip: 'End chat',
          style: IconButton.styleFrom(
            backgroundColor: const Color(0xFFC8553D),
            foregroundColor: Colors.white,
          ),
          onPressed: _end,
          icon: const Icon(Icons.call_end),
        ),
        const SizedBox(width: 16),
        if (_voice && !_keyboard && !_failed && !starting && _handsFree) ...[
          Flexible(
            child: ActionChip(
              key: const ValueKey('chat-hands-free-status'),
              avatar: Icon(
                _autoPaused
                    ? Icons.mic_none
                    : _autoHearing
                    ? Icons.graphic_eq
                    : Icons.hearing,
              ),
              label: Text(
                _autoPaused
                    ? 'Tap to talk'
                    : _autoHearing
                    ? "I'm listening…"
                    : _autoListening
                    ? 'Your turn, speak'
                    : 'Gatto is talking…',
              ),
              onPressed: _autoPaused
                  ? () => unawaited(_transport?.setHandsFree(true))
                  : null,
            ),
          ),
          const SizedBox(width: 16),
        ],
        if (_voice && !_keyboard && !_failed && !starting && !_handsFree) ...[
          Flexible(
            child: Listener(
              onPointerDown: (event) {
                if (_micPointer != null || _endReason != null || _ended) return;
                setState(() => _micPointer = event.pointer);
                unawaited(_transport?.setMicMuted(false));
              },
              onPointerUp: (event) {
                if (_micPointer == event.pointer) _releaseMic();
              },
              onPointerCancel: (event) {
                if (_micPointer == event.pointer) _releaseMic();
              },
              child: Material(
                shape: const StadiumBorder(),
                color: _micPointer == null
                    ? widget.palette.accentSoft
                    : widget.palette.accent,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_micPointer == null ? Icons.mic_off : Icons.mic),
                      const SizedBox(width: 6),
                      const Flexible(child: Text('Hold to speak')),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
        ],
        if (_voice && !_keyboard && !starting) ...[
          IconButton.filledTonal(
            key: const ValueKey('chat-hands-free'),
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
            icon: Icon(_handsFree ? Icons.touch_app_outlined : Icons.hearing),
          ),
          const SizedBox(width: 16),
        ],
        IconButton.filledTonal(
          key: const ValueKey('chat-input-toggle'),
          tooltip: _keyboard
              ? (_voice ? 'Speak' : 'Microphone is off')
              : 'Type instead',
          onPressed: starting || (!_voice && _keyboard)
              ? null
              : () {
                  _releaseMic();
                  setState(() => _keyboard = !_keyboard);
                },
          icon: Icon(_keyboard ? Icons.mic_none : Icons.keyboard),
        ),
        if (_phrases.isNotEmpty) ...[
          const SizedBox(width: 16),
          IconButton.filledTonal(
            key: const ValueKey('chat-hint'),
            tooltip: 'Hint',
            onPressed: starting ? null : _showHint,
            icon: const Icon(Icons.lightbulb_outline),
          ),
        ],
      ],
    ),
  );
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
    final text = Theme.of(context).textTheme;
    final translation = message.translationEn;
    return Align(
      alignment: g ? Alignment.centerLeft : Alignment.centerRight,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 320),
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          decoration: BoxDecoration(
            color: g ? Colors.white : palette.accent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                message.text,
                style: text.bodyLarge?.copyWith(
                  color: g ? AppColors.ink : palette.onAccent,
                ),
              ),
              if (g) ...[
                if (message.showTranslation && translation != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(translation, style: text.bodySmall),
                  ),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 32),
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
              ] else ...[
                if (message.correction case final c?)
                  Padding(
                    key: const ValueKey('chat-live-correction'),
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      c,
                      style: text.bodySmall?.copyWith(
                        color: palette.onAccent,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                const SizedBox(height: 4),
              ],
            ],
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
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
    padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
    decoration: BoxDecoration(
      color: const Color(0xFFF3E1BE),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Expanded(child: Text(text)),
        TextButton(onPressed: onAction, child: Text(action)),
      ],
    ),
  );
}

typedef _NoticeAction = ({Key key, String label, VoidCallback onPressed});

class _Notice extends StatelessWidget {
  const _Notice({super.key, required this.text, required this.actions});

  final String text;

  /// The first is the primary (filled) button.
  final List<_NoticeAction> actions;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const GattoAvatar(mood: GattoMood.idle, size: 96, animate: false),
          const SizedBox(height: 16),
          Text(text, textAlign: TextAlign.center),
          const SizedBox(height: 16),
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
  );
}
