import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/features/me/memories_screen.dart';

void main() {
  testWidgets('deleting a memory removes it after confirming', (t) async {
    final db = FakeFirebaseFirestore();
    final repo = UserRepository(firestore: db, uid: 'u1');
    for (final (id, fact) in [
      ('m1', 'Loves espresso'),
      ('m2', 'Visits Rome'),
    ]) {
      await db.doc('users/u1/memories/$id').set({
        'fact': fact,
        'createdAt': Timestamp.fromDate(DateTime.utc(2026, 12, 20)),
        'sourceSessionId': 's1',
      });
    }
    await t.pumpWidget(
      ProviderScope(
        overrides: [userRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: buildTheme(RegionPalette.rome),
          home: const Scaffold(
            body: SingleChildScrollView(child: MemoriesList()),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Loves espresso'), findsOneWidget);
    expect(find.text('Visits Rome'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('delete-memory-m1')));
    await t.pumpAndSettle();
    // Cancel keeps it.
    await t.tap(find.text('Keep'));
    await t.pumpAndSettle();
    expect(find.text('Loves espresso'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('delete-memory-m1')));
    await t.pumpAndSettle();
    await t.tap(find.text('Forget it'));
    await t.pumpAndSettle();
    expect(find.text('Loves espresso'), findsNothing);
    expect(find.text('Visits Rome'), findsOneWidget);
    expect((await db.doc('users/u1/memories/m1').get()).exists, isFalse);
  });

  testWidgets('empty state', (t) async {
    final repo = UserRepository(firestore: FakeFirebaseFirestore(), uid: 'u1');
    await t.pumpWidget(
      ProviderScope(
        overrides: [userRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: buildTheme(RegionPalette.rome),
          home: const Scaffold(body: MemoriesList()),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('Nothing yet'), findsOneWidget);
    expect(find.textContaining('Chat with Gatto'), findsOneWidget);
  });
}
