// Renders the speaking ladder, chat hints, chunk review and day win to PNG
// for the PR (docs/screenshots/speaking-ladder/). Skipped in the normal
// test run; generate with:
//   flutter test --dart-define=SCREENSHOTS=true test/screenshots
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/data/analytics.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/domain/progress/daily_flow.dart';
import 'package:viaggio/domain/speech/speaking_ladder.dart';
import 'package:viaggio/features/cards/review_session.dart';
import 'package:viaggio/features/chat/chat_api.dart';
import 'package:viaggio/features/chat/chat_screen.dart';
import 'package:viaggio/features/chat/chat_transport.dart';
import 'package:viaggio/features/games/pattern_voice.dart';
import 'package:viaggio/features/games/speaking_ladder.dart';
import 'package:viaggio/ui/gatto_stage.dart';

import '../features/chat/chat_fakes.dart';
import '../support/fake_pattern_voice.dart';
import '../support/fakes.dart';
import '../support/recording_analytics.dart';

const _enabled = bool.fromEnvironment('SCREENSHOTS');
const _out = '../docs/screenshots/speaking-ladder';
const _size = Size(390, 844);
const _shot = ValueKey('shot');

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> assets) async {
    final loader = FontLoader(family);
    for (final a in assets) {
      loader.addFont(rootBundle.load(a));
    }
    await loader.load();
  }

  await load('Inter', ['assets/fonts/Inter.ttf']);
  await load('PlusJakartaSans', ['assets/fonts/PlusJakartaSans.ttf']);
  await load('packages/cupertino_icons/CupertinoIcons', [
    'packages/cupertino_icons/assets/CupertinoIcons.ttf',
  ]);
  await load('MaterialIcons', ['fonts/MaterialIcons-Regular.otf']);
}

Future<void> _save(WidgetTester t, String name) async {
  await t.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      final image = (e.widget as Image).image;
      await precacheImage(image, e);
    }
  });
  await t.pump();
  await t.runAsync(() async {
    final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(_shot));
    final image = await boundary.toImage(pixelRatio: 1.0);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_out/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Widget _frame(Widget child, {List<Override> overrides = const []}) =>
    ProviderScope(
      overrides: overrides,
      child: RepaintBoundary(
        key: _shot,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(RegionPalette.rome),
          home: child,
        ),
      ),
    );

void main() {
  setUpAll(() async {
    if (_enabled) await _loadFonts();
  });

  const patterns = [
    LessonPattern(
      italian: 'Vorrei un caffè, per favore.',
      english: "I'd like a coffee, please.",
      variant: LessonPattern(
        italian: 'Vorrei un cornetto, per favore.',
        english: "I'd like a croissant, please.",
      ),
    ),
    LessonPattern(
      italian: 'Il conto, per favore.',
      english: 'The bill, please.',
    ),
  ];

  Future<void> ladder(WidgetTester t, FakePatternVoice voice) async {
    await t.binding.setSurfaceSize(_size);
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      _frame(
        Scaffold(
          appBar: AppBar(title: const Text('Word Match')),
          body: SpeakingLadder(
            patterns: patterns,
            voice: voice,
            requestMic: () async => true,
            onDone: (_) {},
          ),
        ),
      ),
    );
    await t.pump();
  }

  Future<void> next(WidgetTester t) async {
    await t.tap(find.byKey(const ValueKey('ladder-next')));
    await t.pumpAndSettle();
  }

  testWidgets('ladder', (t) async {
    final voice = FakePatternVoice(
      heard: ['vorrei un caffè per favore', 'vorrei un caffè'],
    );
    await ladder(t, voice);
    await t.pumpAndSettle();
    await _save(t, '1-listen');

    await next(t);
    await t.tap(find.byKey(const ValueKey('ladder-speak-along')));
    await t.pump();
    for (final db in [
      -50.0, -42, -30, -18, -12, -9, -14, -22, -16, -10, -8, -12, -20, -28, //
      -24, -15, -11, -9, -13, -19, -26, -35, -44, -50,
    ]) {
      voice.loud.add(db.toDouble());
      await t.pump(const Duration(milliseconds: 1));
    }
    await _save(t, '2-shadow');
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();

    // Not pumpAndSettle: that would run the countdown out.
    await t.tap(find.byKey(const ValueKey('ladder-next')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 900));
    await _save(t, '3-anticipate-countdown');
    await t.pump(anticipateCountdown);
    await t.pumpAndSettle();
    await _save(t, '4-anticipate-hold');
    await t.tap(find.byKey(const ValueKey('ladder-hold')));
    await t.pumpAndSettle();
    await _save(t, '5-anticipate-got-it');

    await next(t);
    await t.pump(anticipateCountdown);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('ladder-hold')));
    await t.pumpAndSettle();
    await _save(t, '6-make-it-yours-close');
  }, skip: !_enabled);

  testWidgets('chat hints and target phrases', (t) async {
    final db = FakeFirebaseFirestore();
    final repo = UserRepository(firestore: db, uid: 'u1');
    await repo.markStepDone('rome-1', FlowStep.say);
    await repo.markStepDone('rome-1', FlowStep.listen);
    final transport = FakeChatTransport();
    await t.binding.setSurfaceSize(_size);
    addTearDown(() => t.binding.setSurfaceSize(null));
    final router = GoRouter(
      initialLocation: '/day/rome-1/chat',
      routes: [
        GoRoute(
          path: '/day/:dayId/chat',
          builder: (_, s) => ChatScreen(
            mode: ChatMode.daily,
            dayId: s.pathParameters['dayId'],
          ),
        ),
      ],
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(repo),
          analyticsProvider.overrideWithValue(RecordingAnalytics()),
          contentRepositoryProvider.overrideWithValue(FakeContentRepository()),
          chatApiProvider.overrideWithValue(FakeChatApi()),
          chatTransportFactoryProvider.overrideWithValue(() => transport),
          micPermissionProvider.overrideWithValue(
            FakeMicPermission(granted: true),
          ),
        ],
        child: RepaintBoundary(
          key: _shot,
          child: MaterialApp.router(
            debugShowCheckedModeBanner: false,
            theme: buildTheme(RegionPalette.rome),
            routerConfig: router,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    transport.emit(const GattoSpeaking('Buongiorno! Come ti chiami?', null));
    transport.emit(const UserTranscript('Buongiorno! Mi chiamo Emre.'));
    transport.emit(const GattoSpeaking('Piacere, Emre!', null));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('chat-hint')));
    await t.pumpAndSettle();
    await _save(t, '7-chat-hint-key-word');
    await t.tap(find.byKey(const ValueKey('chat-hint')));
    await t.pumpAndSettle();
    await _save(t, '8-chat-hint-start');
  }, skip: !_enabled);

  Future<void> review(
    WidgetTester t,
    FakeFirebaseFirestore db,
    FakePatternVoice voice, {
    String? dayId,
  }) async {
    final repo = UserRepository(firestore: db, uid: 'u1');
    await db.doc('users/u1').set({
      'name': 'Emre',
      'reason': 'culture',
      'interests': <String>[],
      'measuredLevel': 'a0',
      'dailyMinutes': 10,
      'reminderTime': '08:00',
      'timezone': 'UTC',
      'streak': {'current': 3, 'longest': 3, 'freezes': 1},
    });
    await t.binding.setSurfaceSize(_size);
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      _frame(
        ReviewSession(dayId: dayId),
        overrides: [
          userRepositoryProvider.overrideWithValue(repo),
          analyticsProvider.overrideWithValue(RecordingAnalytics()),
          contentRepositoryProvider.overrideWithValue(
            FakeContentRepository(patterns: patterns),
          ),
          nowProvider.overrideWithValue(() => DateTime(2026, 12, 24, 9)),
          audioPlayerFactoryProvider.overrideWithValue(FakeNarrationPlayer.new),
          patternVoiceFactoryProvider.overrideWithValue(() => voice),
          micPermissionProvider.overrideWithValue(
            FakeMicPermission(granted: true),
          ),
        ],
      ),
    );
    await settle(t);
  }

  testWidgets('chunk review and day win', (t) async {
    final db = FakeFirebaseFirestore();
    await db.doc('users/u1/cards/p_chunk').set({
      'cardId': 'p_chunk',
      'kind': 'pattern',
      'lessonChunk': true,
      'front': 'Il conto, per favore.',
      'back': 'The bill, please.',
      'ease': 2.5,
      'intervalDays': 0,
      'repetitions': 0,
      'due': Timestamp.fromDate(DateTime.utc(2026, 12, 21)),
      'source': 'game',
    });
    final voice = FakePatternVoice(heard: ['il conto per favore']);
    await review(t, db, voice, dayId: 'rome-1');
    await t.pump(const Duration(milliseconds: 700));
    await _save(t, '9-review-chunk-countdown');
    await t.pump(anticipateCountdown);
    await settle(t);
    await t.tap(find.byKey(const ValueKey('review-hold')));
    await settle(t);
    await _save(t, '10-review-chunk-revealed');
    await t.tap(find.byKey(const ValueKey('grade-good')));
    await settle(t);
    await t.pumpAndSettle();
    expect(find.byType(GattoStage), findsNothing);
    await _save(t, '11-day-win-can-say');
  }, skip: !_enabled);
}
