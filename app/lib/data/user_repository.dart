import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:meta/meta.dart';

import '../domain/assessment/skill.dart';
import '../domain/assessment/unit_exam.dart';
import '../domain/cards/card_schedule.dart';
import '../domain/cards/fsrs.dart';
import '../domain/curriculum/cefr.dart';
import '../domain/progress/daily_flow.dart';
import '../domain/progress/streak.dart';
import '../domain/speech/phrase_match.dart';
import '../domain/time/local_date.dart';
import '../domain/user/learning_goal.dart';
import '../domain/user/memory.dart';
import '../domain/user/user_profile.dart';

/// A stored card: its FSRS schedule plus where it was learned.
@immutable
class StoredCard {
  const StoredCard(
    this.schedule,
    this.source, {
    this.kind = CardKind.word,
    this.front,
    this.back,
    this.errors = 0,
    this.lessonChunk = false,
  });
  final CardSchedule schedule;
  final CardSource source;
  final CardKind kind;

  /// Pattern cards only: the better sentence and the learner's own words
  /// (for a [lessonChunk]: the Italian chunk and its English).
  final String? front;
  final String? back;

  /// A pattern card saved from a lesson (a story chunk or sentence), not
  /// from a mistake: there is no "You said" side, [back] is the English.
  final bool lessonChunk;

  /// How many corrections in chat or writing were about this card
  /// (server-counted).
  final int errors;
}

/// What the user has done on one day of the journey.
@immutable
class DayProgress {
  const DayProgress({
    this.started = false,
    this.doneSteps = const {},
    this.completedAtLocal,
  });

  /// `startDay` was called (the day has a `startedAt`).
  final bool started;
  final Set<FlowStep> doneSteps;

  /// Local calendar time the day was finished, as stored by `completeDay`.
  final DateTime? completedAtLocal;

  /// Whether playing [step] now repeats it: it is stored as done, or the
  /// whole day is finished (an old record may not name every step). A replay
  /// is never a new start or completion.
  bool isReplay(FlowStep step) =>
      completedAtLocal != null || doneSteps.contains(step);
}

/// Reads and writes one user's tree under `users/{uid}`.
class UserRepository {
  UserRepository({required FirebaseFirestore firestore, required this.uid})
    : _db = firestore;

  final FirebaseFirestore _db;
  final String uid;

  DocumentReference<Map<String, dynamic>> get _user =>
      _db.collection('users').doc(uid);

  /// Names of concepts due for review at [now] (server-written student
  /// model), weakest first. Unnamed concepts are skipped.
  Future<List<String>> dueConceptNames(DateTime now) async {
    final snap = await _user
        .collection('concept_mastery')
        .where('due', isLessThanOrEqualTo: Timestamp.fromDate(now))
        .get();
    final rows = [
      for (final d in snap.docs)
        if (d.data()['name'] case final String name when name.isNotEmpty)
          (name: name, p: (d.data()['pKnown'] as num?)?.toDouble() ?? 0),
    ]..sort((a, b) => a.p.compareTo(b.p));
    return [for (final r in rows) r.name];
  }

  /// Emits null while no profile has been saved.
  Stream<UserProfile?> watchProfile() =>
      _user.snapshots().map((s) => s.exists ? _profileFrom(s.data()!) : null);

  /// Merges, so fields this does not write (server-side ones) survive.
  Future<void> saveProfile(UserProfile p) => _user.set({
    ..._profileFields(p),
    'streak': {
      'current': p.streak.current,
      'longest': p.streak.longest,
      'freezes': p.streak.freezes,
      'lastActiveDate': p.streak.lastActiveDate == null
          ? null
          : dateOnlyString(p.streak.lastActiveDate!),
    },
  }, SetOptions(merge: true));

  /// Saves onboarding answers without touching the streak: a returning user
  /// who onboards again keeps it, and a new user reads back the initial one.
  /// The first onboarding also stores the level the learner starts at, as
  /// `placementLevel`; the success report reads it. It is never changed, and
  /// [saveProfile] does not know it.
  Future<void> saveOnboarding(UserProfile p) async {
    var firstLevel = false;
    try {
      firstLevel = (await _user.get()).data()?['placementLevel'] == null;
    } on Object {
      // Unknown: [raiseLevel] fills it in when it is missing.
    }
    await _user.set({
      ..._profileFields(p),
      if (firstLevel) 'placementLevel': p.measuredLevel.toLowerCase(),
    }, SetOptions(merge: true));
  }

  /// Raises the stored level after the [passed] level exam. Writes only the
  /// level, and only when it changes; the old one becomes `placementLevel` if
  /// none is stored (see [saveOnboarding]). A transaction, so a stale cache can
  /// never lower a level another device has raised; it fails offline.
  Future<void> raiseLevel(Cefr passed) => _db.runTransaction((tx) async {
    final stored = (await tx.get(_user)).data();
    final current = stored?['measuredLevel'];
    if (current is! String) return;
    final level = levelAfterPassing(passed, current);
    if (level == current.toLowerCase()) return;
    tx.update(_user, {
      'measuredLevel': level,
      if (stored?['placementLevel'] == null)
        'placementLevel': current.toLowerCase(),
    });
  });

  static Map<String, Object?> _profileFields(UserProfile p) => {
    'name': p.name,
    'goal': p.goal.id,
    'interests': p.interests,
    'measuredLevel': p.measuredLevel,
    'dailyMinutes': p.dailyMinutes,
    'reminderTime': p.reminderTime,
    'timezone': p.timezone,
    'onboardingRoleplayDone': p.onboardingRoleplayDone,
    'selfLevel': p.selfLevel,
    'reviewPromptAnswer': p.reviewPromptAnswer,
    'highlightedPlan': p.highlightedPlan,
    'onboardingCompletedAt': p.onboardingCompletedAt == null
        ? null
        : Timestamp.fromDate(p.onboardingCompletedAt!),
  };

  /// Records when a day was first opened. Write-only (no read, works
  /// offline); the Course screen must call it once, when the day is first
  /// opened, because repeating it overwrites `startedAt`.
  Future<void> startDay(String dayId) =>
      _user.collection('days').doc(dayId).set({
        'startedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

  /// Idempotent and write-only: repeated calls leave a single entry
  /// (arrayUnion); works without a prior document and offline.
  Future<void> markStepDone(String dayId, FlowStep step) =>
      _user.collection('days').doc(dayId).set({
        'doneSteps': FieldValue.arrayUnion([step.name]),
      }, SetOptions(merge: true));

  /// Stores [localNow] as an ISO-8601 local date-time string without any
  /// timezone conversion or offset (e.g. `2026-12-22T21:05:07.000`), so the
  /// user's own calendar day is preserved regardless of where it is read.
  Future<void> completeDay(String dayId, DateTime localNow) {
    assert(!localNow.isUtc, 'completeDay expects a local DateTime, not UTC');
    return _user.collection('days').doc(dayId).set({
      'completedAtLocal': localNow.toIso8601String(),
    }, SetOptions(merge: true));
  }

  /// Progress of every day that has a document, keyed by day id
  /// (e.g. `rome-1`).
  Stream<Map<String, DayProgress>> watchDays() => _user
      .collection('days')
      .snapshots()
      .map(
        (q) => {
          for (final d in q.docs)
            d.id: DayProgress(
              started: d.data().containsKey('startedAt'),
              doneSteps: {
                for (final n in (d.data()['doneSteps'] as List?) ?? const [])
                  ?flowStepFromStored(n as String),
              },
              completedAtLocal: d.data()['completedAtLocal'] == null
                  ? null
                  : DateTime.parse(d.data()['completedAtLocal'] as String),
            ),
        },
      );

  /// Records a weekly writing at [localNow], stored like `completeDay` as a
  /// local ISO-8601 date-time so the learner's calendar day is kept.
  Future<void> recordWriting(DateTime localNow) {
    assert(!localNow.isUtc, 'recordWriting expects a local DateTime');
    return _user.set({
      'lastWritingAtLocal': localNow.toIso8601String(),
    }, SetOptions(merge: true));
  }

  /// The last weekly writing (local), or null if there was none.
  Stream<DateTime?> watchLastWriting() => _user.snapshots().map((s) {
    final v = s.data()?['lastWritingAtLocal'];
    return v is String ? DateTime.tryParse(v) : null;
  });

  /// Stores [e] in `users/{uid}/skills`, one document per skill and
  /// source, so repeating an activity replaces its evidence.
  Future<void> addSkillEvidence(SkillEvidence e) =>
      _user.collection('skills').doc(skillEvidenceId(e.skill, e.source)).set({
        'skill': e.skill.name,
        'score': e.score,
        'at': Timestamp.fromDate(e.at),
        'source': e.source,
      });

  /// Stores [e] unless its skill and source already have evidence, so a
  /// replay fills a gap but never replaces the first play's. Like
  /// `addCardIfAbsent`, offline this checks the local cache.
  Future<void> addSkillEvidenceIfAbsent(SkillEvidence e) async {
    final stored = await watchSkillEvidence().first;
    if (stored.any((s) => s.skill == e.skill && s.source == e.source)) return;
    await addSkillEvidence(e);
  }

  /// Every stored piece of skill evidence; unknown skills are skipped.
  Stream<List<SkillEvidence>> watchSkillEvidence() => _user
      .collection('skills')
      .snapshots()
      .map(
        (q) => [
          for (final d in q.docs)
            if (Skill.fromName(d.data()['skill']) case final skill?)
              SkillEvidence(
                skill: skill,
                score: (d.data()['score'] as num?)?.toDouble() ?? 0,
                at:
                    (d.data()['at'] as Timestamp?)?.toDate().toUtc() ??
                    DateTime.utc(1970),
                source: d.data()['source'] as String? ?? '',
              ),
        ],
      );

  /// Stores a unit exam result in `users/{uid}/exams/{unitId}`. A passed
  /// exam is never replaced by a later failed attempt (the stamp stays).
  Future<void> saveExamResult(String unitId, ExamResult r, DateTime at) async {
    final ref = _user.collection('exams').doc(unitId);
    final existing = await ref.get();
    if (existing.data()?['passed'] == true && !r.passed) return;
    await ref.set({
      'scores': {for (final e in r.scores.entries) e.key.name: e.value},
      'passed': r.passed,
      'weakTopics': r.weakTopics,
      'takenAt': Timestamp.fromDate(at),
    });
  }

  /// Every unit's latest kept exam result, keyed by unit id.
  Stream<Map<String, ExamResult>> watchExamResults() => _user
      .collection('exams')
      .snapshots()
      .map(
        (q) => {
          for (final d in q.docs)
            d.id: ExamResult(
              scores: {
                for (final e
                    in ((d.data()['scores'] as Map?) ?? const {}).entries)
                  ?Skill.fromName(e.key): (e.value as num).toDouble(),
              },
              passed: d.data()['passed'] == true,
              weakTopics: [
                for (final t in (d.data()['weakTopics'] as List?) ?? const [])
                  if (t is String) t,
              ],
              takenAt: (d.data()['takenAt'] as Timestamp?)?.toDate().toUtc(),
            ),
        },
      );

  /// The review pack after a failed exam: pattern cards about the weak
  /// [topics] (sharing a word of four letters or more) move to the head of
  /// the review queue, due before every other card. When none matches,
  /// every pattern card does. Returns how many cards were queued.
  Future<int> queueReviewPack(List<String> topics, DateTime now) async {
    final docs = (await _user.collection('cards').get()).docs;
    var head = now.toUtc();
    for (final d in docs) {
      final due = (d.data()['due'] as Timestamp?)?.toDate().toUtc();
      if (due != null && due.isBefore(head)) head = due;
    }
    head = head.subtract(const Duration(minutes: 1));
    final patterns = [
      for (final d in docs)
        if (d.data()['kind'] == 'pattern') d,
    ];
    final keys = {
      for (final t in topics)
        for (final w in speechWords(t))
          if (w.length >= 4) w,
    };
    bool matches(QueryDocumentSnapshot<Map<String, dynamic>> d) =>
        speechWords('${d.data()['front'] ?? ''} ${d.data()['back'] ?? ''}')
            .any(keys.contains);
    final matching = patterns.where(matches).toList();
    final pack = matching.isEmpty ? patterns : matching;
    final batch = _db.batch();
    for (final d in pack) {
      batch.update(d.reference, {'due': Timestamp.fromDate(head)});
    }
    await batch.commit();
    return pack.length;
  }

  /// `due` is stored as an instant; the UTC DateTime is the contract on read.
  Future<void> upsertCard(CardSchedule c, CardSource source) =>
      _user.collection('cards').doc(c.cardId).set({
        ..._scheduleFields(c),
        'source': source.name,
        // Merge: a pattern card keeps its kind, front and back.
      }, SetOptions(merge: true));

  /// Writes a new pattern card saved from a lesson: [front] is the Italian,
  /// [back] the English, [source] the step it came from (the story, or the
  /// Say step's patterns). Overwrites; callers check it is absent first.
  Future<void> upsertLessonChunkCard(
    CardSchedule c, {
    required String front,
    required String back,
    CardSource source = CardSource.story,
  }) => _user.collection('cards').doc(c.cardId).set({
    ..._scheduleFields(c),
    'source': source.name,
    'kind': 'pattern',
    'front': front,
    'back': back,
    'lessonChunk': true,
  });

  Stream<List<StoredCard>> watchCards() => _user
      .collection('cards')
      .snapshots()
      .map(
        (q) => [
          for (final d in q.docs)
            StoredCard(
              _scheduleFrom(d.id, d.data()),
              CardSource.values.byName(d['source'] as String),
              kind: d.data()['kind'] == 'pattern'
                  ? CardKind.pattern
                  : CardKind.word,
              front: d.data()['front'] as String?,
              back: d.data()['back'] as String?,
              errors: (d.data()['errors'] as num?)?.toInt() ?? 0,
              lessonChunk: d.data()['lessonChunk'] == true,
            ),
        ],
      );

  /// `createdAt` is returned in UTC.
  Stream<List<Memory>> watchMemories() => _user
      .collection('memories')
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map(
        (q) => [
          for (final d in q.docs)
            Memory(
              id: d.id,
              fact: d['fact'] as String,
              createdAt: (d['createdAt'] as Timestamp).toDate().toUtc(),
              sourceSessionId: d['sourceSessionId'] as String,
            ),
        ],
      );

  Future<void> deleteMemory(String id) =>
      _user.collection('memories').doc(id).delete();

  /// A card's schedule fields: the FSRS state, `due` (the queue field),
  /// and the SM-2 fields older app builds read (`ease`, `intervalDays`,
  /// `repetitions`).
  static Map<String, Object?> _scheduleFields(CardSchedule c) {
    final m = c.memory;
    return {
      'cardId': c.cardId,
      'due': Timestamp.fromDate(c.due),
      'stability': m.stability,
      'difficulty': m.difficulty,
      'reps': m.reps,
      'lapses': m.lapses,
      'fsrsState': _stateNames[m.state],
      'scheduledDays': m.scheduledDays,
      'lastReview': m.lastReview == null
          ? null
          : Timestamp.fromDate(m.lastReview!),
      'ease': c.legacyEase,
      'intervalDays': c.legacyIntervalDays,
      'repetitions': c.legacyRepetitions,
    };
  }

  static const _stateNames = {
    CardState.newCard: 'new',
    CardState.learning: 'learning',
    CardState.review: 'review',
    CardState.relearning: 'relearning',
  };

  /// Reads a card's schedule. A card without FSRS fields (scheduled by
  /// SM-2, or created by the server) is migrated here, in memory; its FSRS
  /// fields are written on its first review.
  static CardSchedule _scheduleFrom(String id, Map<String, dynamic> d) {
    final due = (d['due'] as Timestamp).toDate().toUtc();
    final state = _stateNames.entries
        .where((e) => e.value == d['fsrsState'])
        .map((e) => e.key)
        .firstOrNull;
    if (state == null) {
      return CardSchedule.fromSm2(
        cardId: id,
        ease: (d['ease'] as num?)?.toDouble() ?? 2.5,
        intervalDays: (d['intervalDays'] as num?)?.toInt() ?? 0,
        repetitions: (d['repetitions'] as num?)?.toInt() ?? 0,
        due: due,
      );
    }
    return CardSchedule(
      cardId: id,
      memory: FsrsCard(
        due: due,
        stability: (d['stability'] as num).toDouble(),
        difficulty: (d['difficulty'] as num).toDouble(),
        reps: (d['reps'] as num).toInt(),
        lapses: (d['lapses'] as num?)?.toInt() ?? 0,
        state: state,
        scheduledDays: (d['scheduledDays'] as num?)?.toInt() ?? 0,
        lastReview: (d['lastReview'] as Timestamp?)?.toDate().toUtc(),
      ),
    );
  }

  static UserProfile _profileFrom(Map<String, dynamic> m) {
    final s = (m['streak'] as Map<String, dynamic>?) ?? const {};
    const init = StreakState.initial();
    final last = s['lastActiveDate'] as String?;
    return UserProfile(
      name: m['name'] as String,
      goal: goalFromStored(
        goal: m['goal'] as String?,
        legacyReason: m['reason'] as String?,
      ),
      interests: List<String>.from(m['interests'] as List),
      measuredLevel: m['measuredLevel'] as String,
      dailyMinutes: (m['dailyMinutes'] as num).toInt(),
      reminderTime: m['reminderTime'] as String,
      timezone: m['timezone'] as String,
      streak: StreakState(
        current: (s['current'] as num?)?.toInt() ?? init.current,
        longest: (s['longest'] as num?)?.toInt() ?? init.longest,
        freezes: (s['freezes'] as num?)?.toInt() ?? init.freezes,
        lastActiveDate: last == null ? null : DateTime.parse(last),
      ),
      onboardingRoleplayDone: m['onboardingRoleplayDone'] as bool? ?? false,
      selfLevel: m['selfLevel'] as String?,
      reviewPromptAnswer: m['reviewPromptAnswer'] as String?,
      highlightedPlan: m['highlightedPlan'] as String?,
      onboardingCompletedAt: (m['onboardingCompletedAt'] as Timestamp?)
          ?.toDate()
          .toUtc(),
    );
  }
}

/// Document id for one skill's evidence from one source (no `/`).
String skillEvidenceId(Skill skill, String source) =>
    '${skill.name}_${source.replaceAll(RegExp(r'[^A-Za-z0-9_:.-]'), '_')}';
