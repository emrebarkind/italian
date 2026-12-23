import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:viaggio/features/gatto/gatto_avatar.dart';
import 'package:viaggio/features/onboarding/onboarding_kit.dart';

void main() {
  test('choice labels split into a title and a subtitle', () {
    expect(splitChoiceLabel('10 min · Regular'), (
      title: '10 min',
      subtitle: 'Regular',
    ));
    expect(splitChoiceLabel('Rusty — studied before'), (
      title: 'Rusty',
      subtitle: 'Studied before',
    ));
    expect(splitChoiceLabel('Rome'), (title: 'Rome', subtitle: null));
  });

  testWidgets('a choice card taps, and shows its selected state', (t) async {
    var taps = 0;
    await t.pumpWidget(
      MaterialApp(
        home: OnboardingShad(
          child: Scaffold(
            body: ChoiceCard.label(
              '5 min · Casual',
              selected: true,
              onTap: () => taps++,
            ),
          ),
        ),
      ),
    );
    expect(find.text('5 min'), findsOneWidget);
    expect(find.text('Casual'), findsOneWidget);
    expect(find.byIcon(LucideIcons.chevronRight), findsOneWidget);
    await t.tap(find.text('5 min'));
    expect(taps, 1);
  });

  testWidgets('a chunky button fires when enabled and not when disabled', (
    t,
  ) async {
    var taps = 0;
    Future<void> pump(VoidCallback? onPressed) => t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OnboardingButton(label: 'Continue', onPressed: onPressed),
        ),
      ),
    );
    await pump(() => taps++);
    await t.tap(find.text('Continue'));
    expect(taps, 1);
    await pump(null);
    await t.tap(find.text('Continue'));
    expect(taps, 1);
  });

  testWidgets('Gatto speaks the question from a bubble', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: OnboardingShad(
          child: Scaffold(
            body: GattoSays(lines: ['Piacere!', 'Where are you going?']),
          ),
        ),
      ),
    );
    expect(find.text('Piacere!'), findsOneWidget);
    expect(find.text('Where are you going?'), findsOneWidget);
    expect(
      t.widget<GattoAvatar>(find.byType(GattoAvatar)).mood,
      GattoMood.talking,
    );
  });
}
