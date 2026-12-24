import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/features/speak/speak_screen.dart';
import 'package:viaggio/ui/gatto_button.dart';
import 'package:viaggio/ui/gatto_stage.dart';

void main() {
  testWidgets('Gatto says one line and the one button opens free chat', (
    t,
  ) async {
    final db = FakeFirebaseFirestore();
    await db.doc('users/u1').set({
      'name': 'Sam',
      'interests': <String>[],
      'measuredLevel': 'a0',
      'dailyMinutes': 10,
      'reminderTime': '08:00',
      'timezone': 'UTC',
    });
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const SpeakScreen()),
        GoRoute(path: '/chat', builder: (_, _) => const Text('at /chat')),
      ],
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(
            UserRepository(firestore: db, uid: 'u1'),
          ),
        ],
        child: MaterialApp.router(
          theme: buildTheme(RegionPalette.rome),
          routerConfig: router,
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('screen-speak')), findsOneWidget);
    expect(find.byType(GattoStage), findsOneWidget);
    expect(find.text('Ciao Sam! Shall we talk?'), findsOneWidget);
    expect(find.byType(GattoButton), findsOneWidget);
    expect(find.text('Talk with Gatto'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('talk-with-gatto')));
    await t.pumpAndSettle();
    expect(find.text('at /chat'), findsOneWidget);
  });
}
