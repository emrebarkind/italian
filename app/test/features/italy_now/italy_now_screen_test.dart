import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/domain/progress/streak.dart';
import 'package:viaggio/domain/user/user_profile.dart';
import 'package:viaggio/features/italy_now/italy_now_screen.dart';
import 'package:viaggio/features/italy_now/show_to_local_card.dart';

import 'italy_now_fakes.dart';

void main() {
  late List<String> clipboard;
  late FakePhrasebookRepository repo;

  setUp(() {
    clipboard = [];
    repo = FakePhrasebookRepository();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  UserProfile profile(List<String> cities) => UserProfile(
    name: 'Ada',
    reason: 'travel',
    interests: const [],
    measuredLevel: 'a0',
    dailyMinutes: 10,
    reminderTime: '08:00',
    timezone: 'UTC',
    streak: const StreakState.initial(),
    path: LearningPath.trip,
    tripCities: cities,
  );

  Future<void> pump(
    WidgetTester t, {
    List<String> cities = const ['venice'],
    String? initialCity,
  }) async {
    await t.binding.setSurfaceSize(const Size(430, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          phrasebookRepositoryProvider.overrideWithValue(repo),
          profileProvider.overrideWith((ref) => Stream.value(profile(cities))),
        ],
        child: MaterialApp(home: ItalyNowScreen(initialCity: initialCity)),
      ),
    );
    await t.pumpAndSettle();
  }

  bool selected(WidgetTester t, String city) =>
      t.widget<FilterChip>(find.byKey(ValueKey('city-$city'))).selected;

  testWidgets('cities come from the trip; universal phrases always show', (
    t,
  ) async {
    await pump(t);
    expect(find.byKey(const ValueKey('screen-italy-now')), findsOneWidget);
    expect(selected(t, 'venice'), isTrue);
    expect(selected(t, 'rome'), isFalse);
    expect(find.text('Un caffè, per favore.'), findsOneWidget);
    expect(find.text('Questo vaporetto va a San Marco?'), findsOneWidget);
    expect(find.text("Si può bere l'acqua del nasone?"), findsNothing);
    expect(find.text('oon kahf-FEH'), findsOneWidget);
    expect(find.text('An espresso, please.'), findsOneWidget);
    expect(find.text('112 for any emergency'), findsOneWidget);
    expect(find.text('Validate before every vaporetto'), findsOneWidget);
    expect(find.text('Drink from the nasoni'), findsNothing);
    expect(repo.loads, 1);
  });

  testWidgets('the city query parameter wins over the trip', (t) async {
    await pump(t, initialCity: 'rome');
    expect(selected(t, 'rome'), isTrue);
    expect(selected(t, 'venice'), isFalse);
    expect(find.text("Si può bere l'acqua del nasone?"), findsOneWidget);
  });

  testWidgets('chips change the local selection only', (t) async {
    await pump(t);
    await t.tap(find.byKey(const ValueKey('city-venice')));
    await t.pumpAndSettle();
    // Nothing selected: every city shows.
    expect(find.text("Si può bere l'acqua del nasone?"), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('city-rome')));
    await t.pumpAndSettle();
    expect(find.text('Questo vaporetto va a San Marco?'), findsNothing);
    expect(find.text('Drink from the nasoni'), findsOneWidget);
  });

  testWidgets('search ignores accents; category chips filter', (t) async {
    await pump(t);
    await t.enterText(find.byKey(const ValueKey('italy-now-search')), 'caffe');
    await t.pumpAndSettle();
    expect(find.text('Un caffè, per favore.'), findsOneWidget);
    expect(find.text('Aiuto!'), findsNothing);

    await t.enterText(find.byKey(const ValueKey('italy-now-search')), '');
    await t.tap(find.byKey(const ValueKey('category-emergency_pharmacy')));
    await t.pumpAndSettle();
    expect(find.text('Aiuto!'), findsOneWidget);
    expect(find.text('Un caffè, per favore.'), findsNothing);

    await t.tap(find.byKey(const ValueKey('category-all')));
    await t.pumpAndSettle();
    expect(find.text('Un caffè, per favore.'), findsOneWidget);

    await t.enterText(find.byKey(const ValueKey('italy-now-search')), 'zzz');
    await t.pumpAndSettle();
    expect(find.text('No phrases match.'), findsOneWidget);
  });

  testWidgets('tapping a phrase copies the Italian', (t) async {
    await pump(t);
    await t.tap(find.text('Un caffè, per favore.'));
    await t.pump();
    expect(clipboard, ['Un caffè, per favore.']);
    expect(find.text('Copied'), findsOneWidget);
  });

  testWidgets('Show to local opens a large, closable card', (t) async {
    await pump(t);
    await t.tap(
      find.descendant(
        of: find.byKey(const ValueKey('phrase-p_coffee')),
        matching: find.byTooltip('Show to local'),
      ),
    );
    await t.pumpAndSettle();
    final card = find.byType(ShowToLocalCard);
    expect(card, findsOneWidget);
    expect(
      find.descendant(of: card, matching: find.text('Un caffè, per favore.')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('An espresso, please.')),
      findsOneWidget,
    );
    final italian = t.widget<Text>(
      find.descendant(of: card, matching: find.text('Un caffè, per favore.')),
    );
    expect(italian.style!.fontSize, greaterThanOrEqualTo(40));
    await t.tap(find.byTooltip('Close'));
    await t.pumpAndSettle();
    expect(find.byType(ShowToLocalCard), findsNothing);
  });
}
