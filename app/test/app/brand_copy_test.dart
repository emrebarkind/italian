import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/features/onboarding/level_test.dart';
import 'package:viaggio/features/onboarding/onboarding_script.dart';
import 'package:viaggio/features/reminders/reminder_scheduler.dart';

const _oldBrand = ['Giulia', 'Viaggio'];

void main() {
  test('onboarding and reminder lines speak as Gatto', () {
    final lines = [
      greeting,
      askGoal,
      askInterests,
      askLevel,
      askMinutes,
      askReminder,
      startRome,
      for (final level in Cefr.values) levelResult(level),
      skipAhead,
      nicePlan('Sam'),
    ].map((l) => l.text).followedBy(gattoReminderLines);
    for (final line in lines) {
      for (final old in _oldBrand) {
        expect(line, isNot(contains(old)), reason: line);
      }
    }
    expect(greeting.text, contains("I'm Gatto"));
  });

  test('no app source mentions the old brand or guide', () {
    // Lower-case ids such as `package:viaggio/` and the `giuliaRole` CMS
    // field are data contracts, not copy, so the check is case-sensitive.
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      // Giulia is back as a cast member (the Florence bookseller), never as
      // the guide. Her name may appear only where the cast is defined.
      final cast = f.path.endsWith('ui/scene_art.dart');
      final source = f.readAsLinesSync();
      for (var i = 0; i < source.length; i++) {
        final line = cast ? source[i].replaceAll('Giulia', '') : source[i];
        if (_oldBrand.any(line.contains)) {
          hits.add('${f.path}:${i + 1}: ${source[i].trim()}');
        }
      }
    }
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('the microphone prompt names Gatto', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    final mic = RegExp(
      r'<key>NSMicrophoneUsageDescription</key>\s*<string>([^<]*)</string>',
    ).firstMatch(plist);
    expect(mic?.group(1), contains('Gatto'));
  });

  test('no app copy mentions travel', () {
    final travel = RegExp(
      r'\b(trip|trips|travel\w*|tourist\w*|itinerary|before you go|'
      r'in italy now|trip pass|passport)\b',
      caseSensitive: false,
    );
    final files = [
      File('pubspec.yaml'),
      ...Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart')),
    ];
    final hits = <String>[];
    for (final f in files) {
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (travel.hasMatch(lines[i])) {
          hits.add('${f.path}:${i + 1}: ${lines[i].trim()}');
        }
      }
    }
    expect(hits, isEmpty, reason: hits.join('\n'));
  });
}
