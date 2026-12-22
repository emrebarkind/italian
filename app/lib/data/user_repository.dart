import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:meta/meta.dart';

import '../domain/cards/sm2.dart';
import '../domain/progress/daily_flow.dart';
import '../domain/progress/streak.dart';
import '../domain/user/memory.dart';
import '../domain/user/user_profile.dart';

/// A stored card: its SM-2 schedule plus where it was learned.
@immutable
class StoredCard {
  const StoredCard(this.schedule, this.source);
  final CardSchedule schedule;
  final CardSource source;
}

/// Reads and writes one user's tree under `users/{uid}`.
class UserRepository {
  UserRepository({required FirebaseFirestore firestore, required this.uid})
    : _db = firestore;

  final FirebaseFirestore _db;
  final String uid;

  DocumentReference<Map<String, dynamic>> get _user =>
      _db.collection('users').doc(uid);

  /// Emits null while no profile has been saved.
  Stream<UserProfile?> watchProfile() =>
      _user.snapshots().map((s) => s.exists ? _profileFrom(s.data()!) : null);

  Future<void> saveProfile(UserProfile p) => _user.set({
    'name': p.name,
    'reason': p.reason,
    'interests': p.interests,
    'measuredLevel': p.measuredLevel,
    'dailyMinutes': p.dailyMinutes,
    'reminderTime': p.reminderTime,
    'timezone': p.timezone,
    'streak': {
      'current': p.streak.current,
      'longest': p.streak.longest,
      'freezes': p.streak.freezes,
      'lastActiveDate': p.streak.lastActiveDate == null
          ? null
          : _dateOnlyString(p.streak.lastActiveDate!),
    },
  });

  /// Idempotent: repeated calls leave a single entry (arrayUnion).
  /// `startedAt` is written on first touch only.
  Future<void> markStepDone(String dayId, FlowStep step) async {
    final ref = _user.collection('days').doc(dayId);
    final existing = await ref.get();
    await ref.set({
      'doneSteps': FieldValue.arrayUnion([step.name]),
      if (!existing.exists || existing.data()?['startedAt'] == null)
        'startedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// Stores [localNow] as an ISO-8601 local date-time string without any
  /// timezone conversion or offset (e.g. `2026-12-22T21:05:07.000`), so the
  /// user's own calendar day is preserved regardless of where it is read.
  Future<void> completeDay(String dayId, DateTime localNow) =>
      _user.collection('days').doc(dayId).set({
        'completedAtLocal': localNow.toIso8601String(),
      }, SetOptions(merge: true));

  Future<void> upsertCard(CardSchedule c, CardSource source) =>
      _user.collection('cards').doc(c.cardId).set({
        'cardId': c.cardId,
        'ease': c.ease,
        'intervalDays': c.intervalDays,
        'repetitions': c.repetitions,
        'due': Timestamp.fromDate(c.due),
        'source': source.name,
      });

  Stream<List<StoredCard>> watchCards() => _user
      .collection('cards')
      .snapshots()
      .map(
        (q) => [
          for (final d in q.docs)
            StoredCard(
              CardSchedule(
                cardId: d.id,
                ease: (d['ease'] as num).toDouble(),
                intervalDays: (d['intervalDays'] as num).toInt(),
                repetitions: (d['repetitions'] as num).toInt(),
                due: (d['due'] as Timestamp).toDate().toUtc(),
              ),
              CardSource.values.byName(d['source'] as String),
            ),
        ],
      );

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

  static String _dateOnlyString(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static UserProfile _profileFrom(Map<String, dynamic> m) {
    final s = (m['streak'] as Map<String, dynamic>?) ?? const {};
    const init = StreakState.initial();
    final last = s['lastActiveDate'] as String?;
    return UserProfile(
      name: m['name'] as String,
      reason: m['reason'] as String,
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
    );
  }
}
