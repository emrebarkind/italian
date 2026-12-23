import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/domain/user/readiness_plan.dart';
import 'package:viaggio/features/onboarding/onboarding_kit.dart';
import 'package:viaggio/features/onboarding/readiness_plan_card.dart';

void main() {
  const plan = ReadinessPlan(
    headline: 'Your Rome readiness plan: 24 days · 5 min/day',
    focus: 'Focus: polite phrases that always sound friendly.',
  );

  Future<void> pump(WidgetTester t, Widget w) async {
    await t.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        home: OnboardingShad(child: Scaffold(body: w)),
      ),
    );
  }

  testWidgets('shows the headline and the focus callout', (t) async {
    await pump(t, ReadinessPlanCard(plan: plan, onContinue: () {}));
    expect(find.text(plan.headline), findsOneWidget);
    expect(find.text(plan.focus), findsOneWidget);
  });

  testWidgets('Continue fires once on a rapid double tap', (t) async {
    var continued = 0;
    await pump(t, ReadinessPlanCard(plan: plan, onContinue: () => continued++));
    final cta = find.byKey(const ValueKey('readiness-continue'));
    await t.tap(cta);
    await t.tap(cta);
    await t.pump();
    expect(continued, 1);
    expect(t.widget<OnboardingButton>(cta).onPressed, isNull);
  });

  testWidgets('busy disables Continue', (t) async {
    var continued = 0;
    await pump(
      t,
      ReadinessPlanCard(plan: plan, busy: true, onContinue: () => continued++),
    );
    await t.tap(find.byKey(const ValueKey('readiness-continue')));
    expect(continued, 0);
  });
}
