import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/app/app.dart';

void main() {
  testWidgets('shell shows four tabs in order', (t) async {
    await t.pumpWidget(
      const ProviderScope(child: ViaggioApp(skipOnboarding: true)),
    );
    await t.pumpAndSettle();
    expect(find.text('Journey'), findsWidgets);
    expect(find.text('Today'), findsWidgets);
    expect(find.text('Cards'), findsWidgets);
    expect(find.text('Me'), findsWidgets);
    final labels = t
        .widgetList<NavigationDestination>(find.byType(NavigationDestination))
        .map((d) => d.label)
        .toList();
    expect(labels, ['Journey', 'Today', 'Cards', 'Me']);
  });

  testWidgets('skipOnboarding true lands on Today', (t) async {
    await t.pumpWidget(
      const ProviderScope(child: ViaggioApp(skipOnboarding: true)),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('screen-today')), findsOneWidget);
  });

  testWidgets('default start is onboarding', (t) async {
    await t.pumpWidget(const ProviderScope(child: ViaggioApp()));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('screen-onboarding')), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('tapping Cards switches branch', (t) async {
    await t.pumpWidget(
      const ProviderScope(child: ViaggioApp(skipOnboarding: true)),
    );
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Cards'),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('screen-cards')), findsOneWidget);
  });
}
