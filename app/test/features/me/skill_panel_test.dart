import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/domain/assessment/skill.dart';
import 'package:viaggio/features/me/skill_panel.dart';

void main() {
  Future<void> pump(WidgetTester t, Map<Skill, double?> levels) => t.pumpWidget(
    MaterialApp(
      theme: buildTheme(RegionPalette.rome),
      home: Scaffold(body: SkillPanel(levels: levels)),
    ),
  );

  testWidgets('four rows; unmeasured skills say so', (t) async {
    await pump(t, {
      Skill.listening: .9,
      Skill.reading: null,
      Skill.speaking: .45,
      Skill.writing: null,
    });
    for (final label in ['Listening', 'Reading', 'Speaking', 'Writing']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Not measured yet'), findsNWidgets(2));
    expect(find.text('90%'), findsOneWidget);
    expect(find.text('45%'), findsOneWidget);
  });

  testWidgets('the weakest row is highlighted', (t) async {
    await pump(t, {
      Skill.listening: .9,
      Skill.reading: .6,
      Skill.speaking: .45,
      Skill.writing: null,
    });
    expect(
      find.byKey(const ValueKey('skill-speaking-weakest')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('skill-reading-weakest')), findsNothing);
    expect(find.text('Focus here'), findsOneWidget);
  });

  testWidgets('nothing measured: no highlight', (t) async {
    await pump(t, {for (final s in Skill.values) s: null});
    expect(find.text('Not measured yet'), findsNWidgets(4));
    expect(find.text('Focus here'), findsNothing);
  });
}
