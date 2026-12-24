import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:audio_session/audio_session.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../data/analytics.dart';
import '../data/content_repository.dart';
import '../data/firebase_analytics_adapter.dart';
import '../data/posthog_analytics_adapter.dart';
import '../data/purchases.dart';
import '../data/revenuecat_purchases.dart';
import '../data/review_prompt.dart';
import '../features/paywall/paywall_service.dart';
import '../features/paywall/superwall_paywall_service.dart';
import '../data/user_repository.dart';
import '../features/chat/chat_api.dart';
import '../features/games/pattern_voice.dart';
import '../features/games/pattern_voice_io.dart';
import '../features/onboarding/scene_voice_io.dart';
import '../firebase_options.dart';
import 'app.dart';
import 'providers.dart';
import 'region_palette.dart';
import 'theme.dart';

/// Sanity project, from `--dart-define=SANITY_PROJECT_ID=...` and
/// `--dart-define=SANITY_DATASET=...` (default `production`).
@immutable
class SanityConfig {
  const SanityConfig({required this.projectId, required this.dataset});

  const SanityConfig.fromEnvironment()
    : projectId = const String.fromEnvironment('SANITY_PROJECT_ID'),
      dataset = const String.fromEnvironment(
        'SANITY_DATASET',
        defaultValue: 'production',
      );

  final String projectId;
  final String dataset;

  bool get isComplete => projectId.isNotEmpty && dataset.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      other is SanityConfig &&
      other.projectId == projectId &&
      other.dataset == dataset;

  @override
  int get hashCode => Object.hash(projectId, dataset);
}

/// The platform services the app starts with. Production uses
/// [FirebaseBootstrapServices]; tests pass fakes.
abstract class BootstrapServices {
  /// Initializes Firebase. Throws [UnsupportedError] when the options are
  /// not configured (the committed `firebase_options.dart` stub).
  Future<void> initializeFirebase();

  /// Restores the signed-in user or signs in anonymously; returns the uid.
  Future<String> signIn();

  UserRepository userRepository(String uid);
  ChatApi chatApi(String uid);
  Analytics analytics();
  ContentRepository contentRepository(SanityConfig config);
}

sealed class BootstrapResult {
  const BootstrapResult();
}

/// Everything is configured and a user is signed in.
final class BootstrapReady extends BootstrapResult {
  const BootstrapReady({required this.uid, required this.overrides});
  final String uid;
  final List<Override> overrides;
}

/// A developer setup step is missing; [steps] say what to do.
final class BootstrapSetupIncomplete extends BootstrapResult {
  const BootstrapSetupIncomplete(this.steps);
  final List<String> steps;
}

/// Starts Firebase, waits for a signed-in uid and only then builds the
/// user-scoped services. Missing configuration yields
/// [BootstrapSetupIncomplete]; a sign-in failure (e.g. offline on first
/// launch) throws, and [GattoRoot] offers Try again.
Future<BootstrapResult> bootstrap(
  BootstrapServices services, {
  SanityConfig sanity = const SanityConfig.fromEnvironment(),
}) async {
  final missing = <String>[];
  var firebaseReady = true;
  try {
    await services.initializeFirebase();
  } on UnsupportedError {
    firebaseReady = false;
    missing.add(
      'Run `flutterfire configure` in app/ to generate '
      'lib/firebase_options.dart, and enable Anonymous sign-in in the '
      'Firebase console.',
    );
  }
  if (!sanity.isComplete) {
    missing.add(
      'Pass --dart-define=SANITY_PROJECT_ID=<project id> (and optionally '
      '--dart-define=SANITY_DATASET=production) to flutter run / build.',
    );
  }
  if (missing.isNotEmpty) return BootstrapSetupIncomplete(missing);
  assert(firebaseReady);

  final uid = await services.signIn();
  final overrides = <Override>[
    userRepositoryProvider.overrideWithValue(services.userRepository(uid)),
    contentRepositoryProvider.overrideWithValue(
      services.contentRepository(sanity),
    ),
    chatApiProvider.overrideWithValue(services.chatApi(uid)),
    sceneVoiceFactoryProvider.overrideWithValue(
      () => RecordSceneVoice(FirebaseFunctions.instance),
    ),
    patternVoiceFactoryProvider.overrideWithValue(
      () => FirebasePatternVoice(FirebaseFunctions.instance),
    ),
  ];
  Analytics analytics = services.analytics();
  if (services is FirebaseBootstrapServices && Platform.isIOS) {
    const posthogKey = String.fromEnvironment('POSTHOG_API_KEY');
    const revenueKey = String.fromEnvironment('REVENUECAT_IOS_KEY');
    const wallKey = String.fromEnvironment('SUPERWALL_API_KEY');
    const timeout = Duration(seconds: 5);
    if (posthogKey.isNotEmpty) {
      try {
        final posthog = PosthogAnalyticsAdapter();
        await posthog.setup(posthogKey).timeout(timeout);
        await posthog.identify(uid).timeout(timeout);
        analytics = FanOutAnalytics([analytics, posthog]);
      } catch (_) {}
    }
    if (revenueKey.isNotEmpty) {
      final purchases = RevenueCatPurchases(revenueKey);
      try {
        await purchases.identify(uid).timeout(timeout);
        overrides.add(purchasesProvider.overrideWithValue(purchases));
        overrides.add(
          reviewPromptProvider.overrideWithValue(InAppReviewPrompt(analytics)),
        );
        if (wallKey.isNotEmpty) {
          final wall = SuperwallPaywallService(purchases, analytics);
          await wall.configure(wallKey, uid).timeout(timeout);
          overrides.add(paywallServiceProvider.overrideWithValue(wall));
        }
      } catch (_) {}
    }
  }
  overrides.add(analyticsProvider.overrideWithValue(analytics));
  return BootstrapReady(uid: uid, overrides: overrides);
}

/// The real services: Firebase (Auth, Firestore, Functions, Analytics) and
/// Sanity with a disk-backed content cache.
class FirebaseBootstrapServices implements BootstrapServices {
  const FirebaseBootstrapServices();

  @override
  Future<void> initializeFirebase() async {
    // Throws UnsupportedError while firebase_options.dart is the stub.
    final options = DefaultFirebaseOptions.currentPlatform;
    if (Firebase.apps.isEmpty) await Firebase.initializeApp(options: options);
    // Gatto talks and listens: play through the speaker even when the
    // ringer is on silent, and let the mic record in the same session.
    try {
      final session = await AudioSession.instance;
      await session.configure(
        AudioSessionConfiguration(
          avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
          avAudioSessionCategoryOptions:
              AVAudioSessionCategoryOptions.defaultToSpeaker |
              AVAudioSessionCategoryOptions.allowBluetooth,
          avAudioSessionMode: AVAudioSessionMode.spokenAudio,
        ),
      );
    } catch (_) {}
  }

  @override
  Future<String> signIn() async {
    final auth = FirebaseAuth.instance;
    // The first event is the restored (persisted) user, or null.
    final restored = await auth.authStateChanges().first;
    final user = restored ?? (await auth.signInAnonymously()).user;
    if (user == null) throw StateError('Anonymous sign-in returned no user.');
    return user.uid;
  }

  @override
  UserRepository userRepository(String uid) =>
      UserRepository(firestore: FirebaseFirestore.instance, uid: uid);

  @override
  ChatApi chatApi(String uid) => FirebaseChatApi(
    functions: FirebaseFunctions.instance,
    db: FirebaseFirestore.instance,
    uid: uid,
  );

  @override
  Analytics analytics() => FirebaseAnalyticsAdapter();

  @override
  ContentRepository contentRepository(SanityConfig config) =>
      SanityContentRepository(
        projectId: config.projectId,
        dataset: config.dataset,
        client: http.Client(),
        cache: FileContentCache(() async {
          final support = await getApplicationSupportDirectory();
          return Directory('${support.path}${Platform.pathSeparator}content');
        }),
      );
}

/// Runs [start] and shows the app once it is ready, a "Setup incomplete"
/// screen when configuration is missing, or Try again when sign-in failed.
class GattoRoot extends StatefulWidget {
  const GattoRoot({
    super.key,
    required this.start,
    this.extraOverrides = const [],
  });

  final Future<BootstrapResult> Function() start;

  /// Added after the bootstrap overrides (tests replace platform plugins).
  final List<Override> extraOverrides;

  @override
  State<GattoRoot> createState() => _GattoRootState();
}

class _GattoRootState extends State<GattoRoot> {
  late Future<BootstrapResult> _result = widget.start();

  @override
  Widget build(BuildContext context) => FutureBuilder<BootstrapResult>(
    future: _result,
    builder: (context, snap) {
      if (snap.hasError) {
        return _plain(
          _Message(
            key: const ValueKey('screen-bootstrap-error'),
            title: "Can't connect",
            body:
                'Gatto needs a connection the first time it starts. '
                'Check your connection and try again.',
            action: (
              key: const ValueKey('bootstrap-retry'),
              label: 'Try again',
              onPressed: () => setState(() {
                _result = widget.start();
              }),
            ),
          ),
        );
      }
      return switch (snap.data) {
        null => _plain(
          const Center(
            key: ValueKey('screen-bootstrap-loading'),
            child: CircularProgressIndicator(),
          ),
        ),
        BootstrapReady(:final overrides) => ProviderScope(
          overrides: [...overrides, ...widget.extraOverrides],
          child: const GattoApp(),
        ),
        BootstrapSetupIncomplete(:final steps) => _plain(
          _Message(
            key: const ValueKey('screen-setup-incomplete'),
            title: 'Setup incomplete',
            body:
                'This build is missing its configuration:\n\n'
                '${steps.map((s) => '• $s').join('\n\n')}',
          ),
        ),
      };
    },
  );

  Widget _plain(Widget home) => MaterialApp(
    title: 'Gatto',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(RegionPalette.brand),
    home: Scaffold(body: SafeArea(child: home)),
  );
}

class _Message extends StatelessWidget {
  const _Message({
    super.key,
    required this.title,
    required this.body,
    this.action,
  });

  final String title;
  final String body;
  final ({Key key, String label, VoidCallback onPressed})? action;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final a = action;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: text.headlineMedium),
            const SizedBox(height: 12),
            Text(body, textAlign: TextAlign.center, style: text.bodyMedium),
            if (a != null) ...[
              const SizedBox(height: 20),
              FilledButton(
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
}
