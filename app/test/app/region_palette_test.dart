import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/app/region_palette.dart';

void main() {
  test('rome accent is terracotta', () {
    expect(RegionPalette.of('rome').accent, const Color(0xFFC0583A));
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
    expect(AppColors.gattoYellow, const Color(0xFFFBD341));
    expect(AppColors.onGattoYellow, AppColors.gattoInk);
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
}
