import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/data/phrasebook_repository.dart';
import 'package:viaggio/domain/italy_now/phrasebook.dart';

class _FileBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(File(key).readAsBytesSync());
}

void main() {
  const cities = ['rome', 'florence', 'venice', 'amalfi'];

  test('the bundled phrasebook is complete and well-formed', () async {
    final book = await PhrasebookRepository(_FileBundle()).load();
    expect(book.phrases.length, inInclusiveRange(36, 60));
    for (final c in PhraseCategory.values) {
      expect(
        book.phrases.where((p) => p.category == c && p.city == null),
        isNotEmpty,
        reason: '$c needs universal phrases',
      );
    }
    for (final city in cities) {
      expect(
        book.phrases.where((p) => p.city == city).length,
        greaterThanOrEqualTo(3),
        reason: city,
      );
      expect(
        book.tips.where((t) => t.city == city).length,
        greaterThanOrEqualTo(2),
        reason: city,
      );
    }
    expect(book.tips.length, greaterThanOrEqualTo(12));
    final ids = [
      ...book.phrases.map((p) => p.id),
      ...book.tips.map((t) => t.id),
    ];
    expect(ids.toSet().length, ids.length, reason: 'ids must be unique');
    for (final p in book.phrases) {
      expect(p.italian.trim(), isNotEmpty);
      expect(p.english.trim(), isNotEmpty);
      expect(p.phonetic.trim(), isNotEmpty);
      expect(p.city == null || cities.contains(p.city), isTrue, reason: p.id);
    }
    for (final t in book.tips) {
      expect(t.title.trim(), isNotEmpty);
      expect(t.body.trim(), isNotEmpty);
    }
  });

  test('the asset folder is declared in pubspec', () {
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains('assets/italy_now/'),
    );
    expect(jsonDecode(File(phrasebookAsset).readAsStringSync()), isA<Map>());
  });
}
