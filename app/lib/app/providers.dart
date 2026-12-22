import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/content_repository.dart';
import '../data/user_repository.dart';
import '../domain/content/models.dart';
import '../domain/user/user_profile.dart';
import '../features/chat/chat_api.dart';
import '../features/chat/chat_transport.dart';
import '../features/chat/elevenlabs_transport.dart';
import '../features/story/narration_controller.dart';

/// The signed-in user's repository. Overridden once Firebase is configured
/// (and in tests with a fake Firestore).
final userRepositoryProvider = Provider<UserRepository>(
  (ref) => throw UnimplementedError('Firebase not configured'),
);

/// Lesson content (Sanity). Overridden once Sanity is configured (and in
/// tests with a fixture-backed fake).
final contentRepositoryProvider = Provider<ContentRepository>(
  (ref) => throw UnimplementedError('Sanity not configured'),
);

/// The current local time; tests pin it.
final nowProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Creates the audio player for story narration and word pronunciation.
final audioPlayerFactoryProvider = Provider<NarrationPlayer Function()>(
  (ref) => JustAudioNarrationPlayer.new,
);

/// Source of randomness for shuffling game options; tests pin a seed.
final gameRandomProvider = Provider<Random>((ref) => Random());

/// Chat callables and session documents. Overridden once Firebase is
/// configured (with [FirebaseChatApi]) and in tests with a fake.
final chatApiProvider = Provider<ChatApi>(
  (ref) => throw UnimplementedError('Firebase not configured'),
);

/// Creates one transport per conversation; tests return a fake.
final chatTransportFactoryProvider = Provider<ChatTransport Function()>(
  (ref) => ElevenLabsTransport.new,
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
