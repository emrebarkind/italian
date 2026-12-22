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
}
