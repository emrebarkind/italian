import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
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
}
