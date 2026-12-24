import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/features/writing/writing_api.dart';
import 'package:viaggio/features/writing/writing_screen.dart';

import '../../support/fakes.dart';

class FakeWritingApi implements WritingApi {
  FakeWritingApi({this.fail = false});
  final bool fail;
  final calls = <({String text, String prompt, String cefr})>[];

  @override
  Future<WritingFeedback> submit({
    required String text,
    required String prompt,
    required String cefr,
  }) async {
    calls.add((text: text, prompt: prompt, cefr: cefr));
    if (fail) throw Exception('offline');
    return const WritingFeedback(
      corrections: [
        WritingCorrection(
          said: 'Io ho andato a Roma.',
          better: 'Sono andato a Roma.',
          note: 'Andare takes essere.',
        ),
      ],
      rewrite: 'Ciao! Sono andato a Roma. Mi piace il caffè.',
      scores: (task: 4, grammar: 2, vocabulary: 3),
    );
  }
}

const _text = 'Ciao. Sono Emre. Io ho andato a Roma.';

void main() {
  late FakeFirebaseFirestore db;
  late UserRepository repo;

  setUp(() async {
    db = FakeFirebaseFirestore();
    repo = UserRepository(firestore: db, uid: 'u1');
    await db.doc('users/u1').set({
      'name': 'Emre',
      'interests': <String>[],
      'measuredLevel': 'A1',
      'dailyMinutes': 10,
      'reminderTime': '08:00',
      'timezone': 'UTC',
      'streak': {'current': 1, 'longest': 1, 'freezes': 1},
    });
  });

  Future<FakeWritingApi> pump(WidgetTester t, {bool fail = false}) async {
    await t.binding.setSurfaceSize(const Size(430, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final api = FakeWritingApi(fail: fail);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(repo),
          writingApiProvider.overrideWithValue(api),
          nowProvider.overrideWithValue(() => DateTime(2026, 12, 24, 9)),
        ],
        child: MaterialApp(
          theme: buildTheme(RegionPalette.rome),
          home: const WritingScreen(),
        ),
      ),
    );
    await settle(t);
    return api;
  }

  ButtonStyleButton submit(WidgetTester t) =>
      t.widget<ButtonStyleButton>(find.byKey(const ValueKey('writing-submit')));

  testWidgets('submit is enabled only for 3 to 5 sentences', (t) async {
    await pump(t);
    expect(find.text('Weekly writing'), findsOneWidget);
    expect(submit(t).onPressed, isNull);
    await t.enterText(
      find.byKey(const ValueKey('writing-input')),
      'Ciao. Sono Emre.',
    );
    await t.pump();
    expect(submit(t).onPressed, isNull);
    await t.enterText(find.byKey(const ValueKey('writing-input')), _text);
    await t.pump();
    expect(submit(t).onPressed, isNotNull);
  });

  testWidgets('shows corrections, rewrite and scores; records the week', (
    t,
  ) async {
    final api = await pump(t);
    await t.enterText(find.byKey(const ValueKey('writing-input')), _text);
    await t.pump();
    await t.tap(find.byKey(const ValueKey('writing-submit')));
    await settle(t);
    expect(api.calls.single.cefr, 'A1');
    expect(find.text('Sono andato a Roma.'), findsOneWidget);
    expect(find.text('Andare takes essere.'), findsOneWidget);
    expect(
      find.text('Ciao! Sono andato a Roma. Mi piace il caffè.'),
      findsOneWidget,
    );
    expect(find.text('Grammar 2/4'), findsOneWidget);
    final ev = await t.runAsync(() => db.collection('users/u1/skills').get());
    expect(ev!.docs.single.data(), containsPair('skill', 'writing'));
    expect(ev.docs.single.data(), containsPair('score', 0.75));
    expect(
      await t.runAsync(() => repo.watchLastWriting().first),
      DateTime(2026, 12, 24, 9),
    );
  });

  testWidgets('a failure keeps the text and nothing is recorded', (t) async {
    await pump(t, fail: true);
    await t.enterText(find.byKey(const ValueKey('writing-input')), _text);
    await t.pump();
    await t.tap(find.byKey(const ValueKey('writing-submit')));
    await settle(t);
    expect(find.textContaining('unavailable'), findsOneWidget);
    expect(find.text(_text), findsOneWidget);
    expect(await t.runAsync(() => repo.watchLastWriting().first), isNull);
  });
}
