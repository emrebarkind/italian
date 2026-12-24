import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/domain/assessment/skill.dart';
import 'package:viaggio/domain/curriculum/cefr.dart';
import 'package:viaggio/features/exam/level_certificate.dart';

void main() {
  testWidgets('names the learner, the level, the date and the skills', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(RegionPalette.rome),
        home: Scaffold(
          body: LevelCertificate(
            name: 'Emre',
            level: Cefr.a1,
            date: DateTime(2027, 3, 5),
            scores: {
              Skill.listening: .9,
              Skill.reading: .8,
              Skill.speaking: .75,
              Skill.writing: .7,
            },
          ),
        ),
      ),
    );
    expect(find.text('Emre completed A1'), findsOneWidget);
    expect(find.text('5 March 2027'), findsOneWidget);
    expect(find.text('Listening 90%'), findsOneWidget);
    expect(find.text('Writing 70%'), findsOneWidget);
  });

  test('certificateDate is day, English month, year', () {
    expect(certificateDate(DateTime(2026, 12, 24)), '24 December 2026');
  });
}
