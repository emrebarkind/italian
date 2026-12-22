import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/user_repository.dart';

/// The signed-in user's repository. Overridden once Firebase is configured
/// (and in tests with a fake Firestore).
final userRepositoryProvider = Provider<UserRepository>(
  (ref) => throw UnimplementedError('Firebase not configured'),
);

/// Whether a profile has been saved. Loading/error means "unknown": the
/// router does not redirect until it is known.
final hasProfileProvider = StreamProvider<bool>(
  (ref) => ref
      .watch(userRepositoryProvider)
      .watchProfile()
      .map((profile) => profile != null),
);
