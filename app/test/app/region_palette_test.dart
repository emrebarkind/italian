import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/app/region_palette.dart';

void main() {
  test('rome accent is terracotta', () {
    expect(RegionPalette.of('rome').accent, const Color(0xFFAF5035));
  });

  test('unknown region falls back to rome', () {
    expect(RegionPalette.of('atlantis'), RegionPalette.of('rome'));
  });

  test('all eight regions have distinct accents', () {
    const ids = [
      'rome',
      'tuscany',
      'milan',
      'venice',
      'naples',
      'puglia',
      'sicily',
      'sardinia',
    ];
    final accents = ids.map((id) => RegionPalette.of(id).accent).toSet();
    expect(accents.length, 8);
  });

  test('gatto yellow is the brand accent with ink on top', () {
    expect(AppColors.gattoYellow, const Color(0xFFF5C518));
    expect(AppColors.onGattoYellow, AppColors.ink);
    expect(RegionPalette.brand.accent, AppColors.gattoYellow);
    expect(RegionPalette.brand.onAccent, AppColors.onGattoYellow);
  });

  test('ink on gatto yellow passes WCAG AA for body text', () {
    double contrast(Color a, Color b) {
      final la = a.computeLuminance();
      final lb = b.computeLuminance();
      final hi = la > lb ? la : lb;
      final lo = la > lb ? lb : la;
      return (hi + 0.05) / (lo + 0.05);
    }

    expect(
      contrast(AppColors.onGattoYellow, AppColors.gattoYellow),
      greaterThanOrEqualTo(4.5),
    );
  });

  double contrast(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    return ((la > lb ? la : lb) + 0.05) / ((la > lb ? lb : la) + 0.05);
  }

  test('text on every region accent passes WCAG AA (4.5:1)', () {
    for (final id in const [
      'rome',
      'tuscany',
      'milan',
      'venice',
      'naples',
      'puglia',
      'sicily',
      'sardinia',
    ]) {
      final p = RegionPalette.of(id);
      expect(
        contrast(p.onAccent, p.accent),
        greaterThanOrEqualTo(4.5),
        reason: id,
      );
    }
  });

  test('Rome accent reads as text on paper (text buttons, links)', () {
    expect(
      contrast(RegionPalette.rome.accent, AppColors.paper),
      greaterThanOrEqualTo(4.5),
    );
  });
}
