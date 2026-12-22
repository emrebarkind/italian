import 'dart:async';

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
