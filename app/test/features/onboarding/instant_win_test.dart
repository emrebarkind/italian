import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/features/gatto/gatto_mood.dart';
import 'package:viaggio/ui/gatto_stage.dart';
import 'package:viaggio/features/onboarding/instant_win.dart';
import 'package:viaggio/features/onboarding/onboarding_script.dart';

void main() {
  const phrases = [
    'Vorrei un caffè, per favore.',
    'Sì, un cornetto, grazie.',
    'Il conto, per favore.',
  ];

  Future<void> pump(WidgetTester t, Widget w) async {
    await t.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(MaterialApp(home: Scaffold(body: w)));
    await t.pumpAndSettle();
  }

  testWidgets('celebrates, lists the phrases and continues', (t) async {
    var continued = 0;
    await pump(t, InstantWin(phrases: phrases, onContinue: () => continued++));
    expect(
      find.text('You said "Il conto, per favore" — in Italian!'),
      findsOneWidget,
    );
    for (final p in phrases) {
      expect(find.text(p), findsOneWidget);
    }
    expect(t.widget<GattoStage>(find.byType(GattoStage)).mood, GattoMood.happy);
    await t.tap(find.byKey(const ValueKey('win-continue')));
    expect(continued, 1);
  });

  testWidgets('a timed-out scene still ends on a win', (t) async {
    await pump(
      t,
      InstantWin(
        phrases: phrases.take(1).toList(),
        completed: false,
        onContinue: () {},
      ),
    );
    expect(
      find.text('You said "Vorrei un caffè, per favore" — in Italian!'),
      findsOne,
    );
    expect(find.text(phrases.first), findsOneWidget);
  });

  testWidgets('nothing said before time ran out', (t) async {
    await pump(
      t,
      InstantWin(phrases: const [], completed: false, onContinue: () {}),
    );
    expect(find.text("Time's up! You'll nail it next time."), findsOneWidget);
  });

  testWidgets('busy disables Continue', (t) async {
    var continued = 0;
    await pump(
      t,
      InstantWin(phrases: phrases, busy: true, onContinue: () => continued++),
    );
    await t.tap(find.byKey(const ValueKey('win-continue')));
    expect(continued, 0);
  });

  testWidgets('completed with no phrases shows the win line', (t) async {
    await pump(t, InstantWin(phrases: const [], onContinue: () {}));
    expect(find.text(winLine.text), findsOneWidget);
    expect(winLine.text, 'You just introduced yourself in Italian!');
  });
}
