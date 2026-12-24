import 'dart:async';

import '../domain/cards/pattern_card_id.dart';
import '../domain/cards/sm2.dart';
import '../domain/user/user_profile.dart';
import 'user_repository.dart';

/// Adds [cardId] as a new card unless it already exists. `upsertCard`
/// overwrites, which would reset an SM-2 schedule already being learned.
/// Returns true when a card was added.
Future<bool> addCardIfAbsent(
  UserRepository repo,
  String cardId,
  DateTime now,
  CardSource source,
) async {
  final existing = await repo.watchCards().first;
  if (existing.any((c) => c.schedule.cardId == cardId)) return false;
  unawaited(repo.upsertCard(CardSchedule.newCard(cardId, now.toUtc()), source));
  return true;
}

/// Saves an Italian chunk or sentence from a lesson for review, with its
/// English, as a pattern card (id from [patternCardId]). A card that already
/// exists (saved before, or the same sentence corrected in chat) is left
/// alone so its schedule is never reset. Returns true when a card was added.
Future<bool> addLessonChunkIfAbsent(
  UserRepository repo, {
  required String italian,
  required String english,
  required DateTime now,
}) async {
  final front = italian.trim();
  final id = patternCardId(front);
  final existing = await repo.watchCards().first;
  if (existing.any((c) => c.schedule.cardId == id)) return false;
  unawaited(
    repo.upsertLessonChunkCard(
      CardSchedule.newCard(id, now.toUtc()),
      front: front,
      back: english.trim(),
    ),
  );
  return true;
}
