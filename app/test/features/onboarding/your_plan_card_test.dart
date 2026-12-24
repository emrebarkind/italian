import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/domain/curriculum/can_do.dart';
import 'package:viaggio/domain/curriculum/cefr.dart';
import 'package:viaggio/domain/user/your_plan.dart';
import 'package:viaggio/features/onboarding/your_plan_card.dart';

void main() {
  Future<void> pump(WidgetTester t, Widget w) async {
    await t.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(MaterialApp(home: Scaffold(body: w)));
  }

  testWidgets('shows level, first unit, can-do goals and minutes', (t) async {
    var continued = 0;
    await pump(
      t,
      YourPlanCard(
        plan: buildYourPlan(level: Cefr.a1, dailyMinutes: 10),
        onContinue: () => continued++,
      ),
    );
    expect(find.text('Your plan'), findsOneWidget);
    expect(find.text('Starting level: A1'), findsOneWidget);
    expect(find.text('First unit: Rome'), findsOneWidget);
    expect(
      find.text('Further units are coming soon — you can breeze through Rome.'),
      findsOneWidget,
    );
    expect(find.text('By the end of A1 you can:'), findsOneWidget);
    for (final goal in canDoFor(Cefr.a1)) {
      expect(find.text(goal), findsOneWidget);
    }
    expect(find.text('10 min a day'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('plan-continue')));
    expect(continued, 1);
  });

  testWidgets('A0: no coming-soon note', (t) async {
    await pump(
      t,
      YourPlanCard(
        plan: buildYourPlan(level: Cefr.a0, dailyMinutes: 5),
        onContinue: () {},
      ),
    );
    expect(find.text('Starting level: A0'), findsOneWidget);
    expect(find.textContaining('coming soon'), findsNothing);
  });

  testWidgets('busy disables Continue', (t) async {
    var continued = 0;
    await pump(
      t,
      YourPlanCard(
        plan: buildYourPlan(level: Cefr.a0, dailyMinutes: 5),
        busy: true,
        onContinue: () => continued++,
      ),
    );
    await t.tap(find.byKey(const ValueKey('plan-continue')));
    expect(continued, 0);
  });
}
