import 'dart:async';
import 'dart:math';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart'
    show BuildContext, TimeOfDay, showTimePicker;

import '../data/analytics.dart';
import '../data/content_repository.dart';
import '../data/user_repository.dart';
import '../domain/assessment/level_exam.dart';
import '../domain/assessment/skill.dart';
import '../domain/curriculum/cefr.dart';
import '../domain/curriculum/units.dart';
import '../domain/assessment/unit_exam.dart';
import '../domain/content/models.dart';
import '../domain/progress/scene_access.dart';
import '../domain/time/local_date.dart';
import '../domain/user/user_profile.dart';
import '../features/chat/chat_api.dart';
import '../features/chat/chat_transport.dart';
import '../features/chat/push_to_talk_io.dart';
import '../features/chat/push_to_talk_transport.dart';
import '../features/onboarding/first_words_scene.dart';
import '../features/reminders/reminder_scheduler.dart';
import '../features/story/narration_controller.dart';
import '../features/writing/writing_api.dart';

/// The signed-in user's repository. Overridden by app/bootstrap.dart after
/// anonymous sign-in (and in tests with a fake Firestore).
final userRepositoryProvider = Provider<UserRepository>(
  (ref) => throw UnimplementedError('Firebase not configured'),
);

/// Lesson content (Sanity). Overridden by app/bootstrap.dart (and in tests
/// with a fixture-backed fake).
final contentRepositoryProvider = Provider<ContentRepository>(
  (ref) => throw UnimplementedError('Sanity not configured'),
);

/// The current local time; tests pin it.
final nowProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Today's local calendar date. It changes at local midnight (a timer) and is
/// re-checked whenever the app returns to the foreground, so an app left open
/// or backgrounded overnight unlocks the next day without a restart.
final currentDateProvider = NotifierProvider<CurrentDate, DateTime>(
  CurrentDate.new,
);

class CurrentDate extends Notifier<DateTime> {
  Timer? _midnight;

  @override
  DateTime build() {
    final listener = AppLifecycleListener(onResume: refresh);
    ref.onDispose(() {
      _midnight?.cancel();
      listener.dispose();
    });
    final today = dateOnly(ref.watch(nowProvider)());
    _scheduleMidnight();
    return today;
  }

  /// Re-reads the clock; listeners are notified only when the date changed.
  void refresh() {
    final today = dateOnly(ref.read(nowProvider)());
    if (today != state) state = today;
    _scheduleMidnight();
  }

  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = ref.read(nowProvider)();
    final next = DateTime(now.year, now.month, now.day + 1);
    // A second of slack so the clock is surely past midnight when it fires.
    _midnight = Timer(next.difference(now) + const Duration(seconds: 1), () {
      _midnight = null;
      refresh();
    });
  }
}

/// Times flow steps and days and emits their analytics events.
final flowTrackerProvider = Provider<FlowTracker>(
  (ref) => FlowTracker(
    analytics: ref.watch(analyticsProvider),
    now: ref.watch(nowProvider),
  ),
);

/// Creates the audio player for story narration and word pronunciation.
final audioPlayerFactoryProvider = Provider<NarrationPlayer Function()>(
  (ref) => JustAudioNarrationPlayer.new,
);

/// Source of randomness for shuffling game options; tests pin a seed.
final gameRandomProvider = Provider<Random>((ref) => Random());

/// Chat callables and session documents. Overridden by app/bootstrap.dart
/// (with [FirebaseChatApi]) and in tests with a fake.
final chatApiProvider = Provider<ChatApi>(
  (ref) => throw UnimplementedError('Firebase not configured'),
);

/// Creates one transport per conversation; tests return a fake. Push to
/// talk over OpenRouter speech for now (the ElevenLabs live call in
/// `elevenlabs_transport.dart` is paused).
final chatTransportFactoryProvider = Provider<ChatTransport Function()>(
  (ref) =>
      () => PushToTalkTransport(
        api: FirebaseTurnApi(
          FirebaseFunctions.instance,
          speakTurnUrl: Uri.parse(
            'https://us-central1-${Firebase.app().options.projectId}'
            '.cloudfunctions.net/speakTurn',
          ),
          idToken: () async => FirebaseAuth.instance.currentUser?.getIdToken(),
        ),
        recorder: RecordVoiceRecorder(),
        player: JustAudioVoicePlayer(),
      ),
);

/// Gatto's voice and ears in the onboarding scene. Null (say it without
/// being heard) unless app/bootstrap.dart provides the real one.
final sceneVoiceFactoryProvider = Provider<SceneVoice? Function()>(
  (ref) =>
      () => null,
);

final micPermissionProvider = Provider<MicPermission>(
  (ref) => const PermissionHandlerMic(),
);

/// Whether a profile has been saved. Loading/error means "unknown": the
/// router does not redirect until it is known.
final hasProfileProvider = StreamProvider<bool>(
  (ref) => ref
      .watch(userRepositoryProvider)
      .watchProfile()
      .map((profile) => profile != null),
);

final profileProvider = StreamProvider<UserProfile?>(
  (ref) => ref.watch(userRepositoryProvider).watchProfile(),
);

/// Progress of every started day, keyed by day id (`rome-1`).
final daysProgressProvider = StreamProvider<Map<String, DayProgress>>(
  (ref) => ref.watch(userRepositoryProvider).watchDays(),
);

final regionsProvider = FutureProvider<List<Region>>(
  (ref) => ref.watch(contentRepositoryProvider).regions(),
);

typedef DayKey = ({String regionId, int number});

final dayContentProvider = FutureProvider.family<Day, DayKey>(
  (ref, key) =>
      ref.watch(contentRepositoryProvider).day(key.regionId, key.number),
);

/// The stops of a region's Course path. No automatic retry: "none approved"
/// is an answer, and the screen offers Retry for real failures.
final courseProvider = FutureProvider.family<List<CourseStop>, String>(
  retry: (_, _) => null,
  (ref, regionId) => ref.watch(contentRepositoryProvider).course(regionId),
);

/// The scenes Speak lists, in its order. Empty when the course has none. An
/// error while the course or the progress cannot be loaded.
final courseScenesProvider = Provider<AsyncValue<List<CourseScene>>>((ref) {
  final regionId = courseUnits.first.id;
  final course = ref.watch(courseProvider(regionId));
  final progress = ref.watch(daysProgressProvider);
  final stops = course.value;
  // "Nothing approved" is an answer, not a failure.
  if (course.error is ContentNotApproved ||
      (stops != null && !stops.any((s) => s.hasScene))) {
    return const AsyncData([]);
  }
  final days = progress.value;
  if (stops != null && days != null) {
    return AsyncData(courseScenes(regionId, stops, days));
  }
  for (final v in <AsyncValue<Object?>>[course, progress]) {
    // While a retry is loading, the list is loading.
    if (v case AsyncValue(
      :final error?,
      :final stackTrace?,
      hasValue: false,
      isLoading: false,
    )) {
      return AsyncError(error, stackTrace);
    }
  }
  return const AsyncLoading();
});

/// Loads again whichever part of [courseScenesProvider] failed.
void retryCourseScenes(WidgetRef ref) {
  final course = courseProvider(courseUnits.first.id);
  if (ref.read(course).hasError) ref.invalidate(course);
  if (ref.read(daysProgressProvider).hasError) {
    ref.invalidate(daysProgressProvider);
  }
}

/// Every word of the Rome days, keyed by word id, and whether that answer is
/// [complete]: every day either loaded or was authoritatively reported as not
/// approved. Only then does a missing word mean "no longer exists" rather
/// than "could not load".
class WordIndex {
  const WordIndex(this.words, {required this.complete});

  final Map<String, Word> words;
  final bool complete;

  Word? operator [](String id) => words[id];
}

/// Cards store only the word id, so this resolves their faces. Days that
/// fail to load (offline) are skipped but make the index incomplete.
final wordsByIdProvider = FutureProvider<WordIndex>(retry: (_, _) => null, (
  ref,
) async {
  final content = ref.watch(contentRepositoryProvider);
  final words = <String, Word>{};
  Object? failure;
  for (var n = 1; n <= 7; n++) {
    try {
      final day = await content.day('rome', n);
      for (final w in day.words) {
        words[w.id] = w;
      }
    } on ContentNotApproved {
      // Authoritative: this day has no approved content.
    } catch (e) {
      failure = e;
    }
  }
  // Nothing loaded: fail so the (empty) result is not cached as success.
  if (words.isEmpty && failure != null) throw failure;
  return WordIndex(words, complete: failure == null);
});

/// Daily reminder scheduling; tests override it with a fake.
final reminderSchedulerProvider = Provider<ReminderScheduler>(
  (ref) => LocalReminderScheduler(),
);

/// Shows the time picker; tests override it.
final timePickerProvider =
    Provider<Future<TimeOfDay?> Function(BuildContext, TimeOfDay)>(
      (ref) =>
          (context, initial) =>
              showTimePicker(context: context, initialTime: initial),
    );

/// The weekly writing feedback callable; tests override it with a fake.
final writingApiProvider = Provider<WritingApi>(
  (ref) => FirebaseWritingApi(FirebaseFunctions.instance),
);

/// When the learner last did the weekly writing (local), or null.
final lastWritingProvider = StreamProvider<DateTime?>(
  (ref) => ref.watch(userRepositoryProvider).watchLastWriting(),
);

/// Every piece of skill evidence the learner has.
final skillEvidenceProvider = StreamProvider<List<SkillEvidence>>(
  (ref) => ref.watch(userRepositoryProvider).watchSkillEvidence(),
);

/// Each skill's level (average of its latest 20 pieces of evidence).
final skillLevelsProvider = Provider<Map<Skill, double?>>(
  (ref) => skillLevels(ref.watch(skillEvidenceProvider).value ?? const []),
);

/// Records skill evidence without ever breaking the screen that earned it.
/// A [replay] only adds evidence that is missing.
Future<void> recordSkillEvidence(
  WidgetRef ref,
  SkillEvidence e, {
  bool replay = false,
}) async {
  try {
    final repo = ref.read(userRepositoryProvider);
    await (replay
        ? repo.addSkillEvidenceIfAbsent(e)
        : repo.addSkillEvidence(e));
  } on Object {
    // Evidence is best effort: a lost measurement is not worth an error.
  }
}

/// A unit's approved exam; fails with ContentNotApproved when there is none.
/// No automatic retry: "none approved" is an answer, and the screen offers
/// Retry for real failures.
final unitExamProvider = FutureProvider.family<UnitExam, String>(
  retry: (_, _) => null,
  (ref, unitId) => ref.watch(contentRepositoryProvider).unitExam(unitId),
);

/// Every unit's kept exam result, keyed by unit id.
final examResultsProvider = StreamProvider<Map<String, ExamResult>>(
  (ref) => ref.watch(userRepositoryProvider).watchExamResults(),
);

/// A level's exam, mixed from the approved exams of every unit at that
/// level. Fails with ContentNotApproved while one of them is missing.
final levelExamProvider = FutureProvider.family<UnitExam, Cefr>(
  retry: (_, _) => null,
  (ref, level) async {
    final content = ref.watch(contentRepositoryProvider);
    final units = courseUnits.where((u) => u.level == level).toList();
    final exams = [for (final u in units) await content.unitExam(u.id)];
    if (exams.isEmpty) {
      throw ContentNotApproved('No units at ${level.label}.');
    }
    return buildLevelExam(level, exams);
  },
);
