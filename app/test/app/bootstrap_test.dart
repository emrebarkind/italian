import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/bootstrap.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/app/gatto_colors.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/data/analytics.dart';
import 'package:viaggio/data/content_repository.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/features/chat/chat_api.dart';

import '../features/chat/chat_fakes.dart';
import '../support/fakes.dart';
import '../support/recording_analytics.dart';

class _FakeServices implements BootstrapServices {
  _FakeServices({this.configured = true, this.signInFailures = 0});

  final bool configured;
  int signInFailures;
  final calls = <String>[];
  final db = FakeFirebaseFirestore();
  final recorded = RecordingAnalytics();
  final content = FakeContentRepository();
  final chat = FakeChatApi();
  SanityConfig? sanitySeen;

  @override
  Future<void> initializeFirebase() async {
    calls.add('init');
    if (!configured) {
      throw UnsupportedError(
        'DefaultFirebaseOptions have not been configured. '
        'Run flutterfire configure.',
      );
    }
  }

  @override
  Future<String> signIn() async {
    calls.add('signIn');
    if (signInFailures > 0) {
      signInFailures--;
      throw Exception('offline');
    }
    return 'anon-uid';
  }

  @override
  UserRepository userRepository(String uid) {
    calls.add('userRepository:$uid');
    return UserRepository(firestore: db, uid: uid);
  }

  @override
  ChatApi chatApi(String uid) {
    calls.add('chatApi:$uid');
    return chat;
  }

  @override
  Analytics analytics() {
    calls.add('analytics');
    return recorded;
  }

  @override
  ContentRepository contentRepository(SanityConfig config) {
    sanitySeen = config;
    return content;
  }
}

const _sanity = SanityConfig(projectId: 'proj', dataset: 'production');

void main() {
  test('signs in before building the user repository', () async {
    final s = _FakeServices();
    final r = await bootstrap(s, sanity: _sanity);
    expect(r, isA<BootstrapReady>());
    expect(s.calls.take(3), ['init', 'signIn', 'userRepository:anon-uid']);
    expect((r as BootstrapReady).uid, 'anon-uid');
    expect(s.sanitySeen, _sanity);
  });

  test(
    'missing Firebase options means setup incomplete, not a crash',
    () async {
      final r = await bootstrap(
        _FakeServices(configured: false),
        sanity: _sanity,
      );
      expect(r, isA<BootstrapSetupIncomplete>());
      expect(
        (r as BootstrapSetupIncomplete).steps.join(),
        contains('flutterfire'),
      );
    },
  );

  test('missing Sanity dart-defines means setup incomplete', () async {
    final s = _FakeServices();
    final r = await bootstrap(
      s,
      sanity: const SanityConfig(projectId: '', dataset: 'production'),
    );
    expect(r, isA<BootstrapSetupIncomplete>());
    expect(
      (r as BootstrapSetupIncomplete).steps.join(),
      contains('SANITY_PROJECT_ID'),
    );
  });

  test('SanityConfig reads dart-defines with a production default', () {
    const c = SanityConfig.fromEnvironment();
    expect(c.dataset, 'production');
    expect(c.isComplete, isFalse); // no --dart-define in tests
  });

  testWidgets('with fakes, the app runs with every override in place', (
    t,
  ) async {
    final s = _FakeServices();
    await s.db.doc('users/anon-uid').set({
      'name': 'Emre',
      'reason': 'travel',
      'interests': <String>[],
      'measuredLevel': 'a0',
      'dailyMinutes': 10,
      'reminderTime': '08:00',
      'timezone': 'UTC',
    });
    await t.binding.setSurfaceSize(const Size(430, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      GattoRoot(
        start: () => bootstrap(s, sanity: _sanity),
        extraOverrides: [
          reminderSchedulerProvider.overrideWithValue(FakeReminderScheduler()),
        ],
      ),
    );
    await settle(t);
    expect(find.byKey(const ValueKey('screen-course')), findsOneWidget);
    expect(find.text('Ciao, Roma!'), findsWidgets);
    expect(t.takeException(), isNull);
    // Analytics is the Firebase one (here: the recording fake), not a no-op.
    expect(s.calls, contains('analytics'));
    expect(s.calls, contains('chatApi:anon-uid'));
  });

  testWidgets('missing options show the friendly setup screen', (t) async {
    await t.pumpWidget(
      GattoRoot(
        start: () =>
            bootstrap(_FakeServices(configured: false), sanity: _sanity),
      ),
    );
    await t.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('screen-setup-incomplete')),
      findsOneWidget,
    );
    expect(find.text('Setup incomplete'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('screens before the app loads use the Gatto brand colour', (
    t,
  ) async {
    await t.pumpWidget(
      GattoRoot(
        start: () =>
            bootstrap(_FakeServices(configured: false), sanity: _sanity),
      ),
    );
    await t.pumpAndSettle();
    final context = t.element(find.text('Setup incomplete'));
    final scheme = Theme.of(context).colorScheme;
    expect(scheme.primary, GattoColors.light.action);
    expect(scheme.secondary, AppColors.gattoYellow);
    expect(scheme.onSecondary, AppColors.onGattoYellow);
  });

  testWidgets('a failed sign-in offers Try again', (t) async {
    final s = _FakeServices(signInFailures: 1);
    await t.pumpWidget(
      GattoRoot(
        start: () => bootstrap(s, sanity: _sanity),
        extraOverrides: [
          reminderSchedulerProvider.overrideWithValue(FakeReminderScheduler()),
        ],
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('bootstrap-retry')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('bootstrap-retry')));
    await settle(t);
    expect(find.byKey(const ValueKey('screen-onboarding')), findsOneWidget);
  });
}
