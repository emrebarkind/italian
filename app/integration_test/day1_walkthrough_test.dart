// Day-1 walkthrough on a real simulator, against the real Firebase project
// and Sanity dataset. It drives onboarding, Rome day 1 (story, notice when
// the day has one, game and pattern practice, review), the chat fallback, the Speak / Keep / Course tabs and Me, printing a
// marker line `STEP NN name @<epoch ms>` after each screen so screenshots taken
// from outside (`xcrun simctl io <udid> screenshot`) can be matched to it.
//
// Run (see app/README.md for the dart-defines):
//   flutter test integration_test/day1_walkthrough_test.dart \
//     -d <simulator udid> \
//     --dart-define=SANITY_PROJECT_ID=<id> --dart-define=SANITY_DATASET=production
//
// Only the OS permission prompts are faked (nothing can tap a system dialog
// from inside the test): notifications report "granted" without asking and
// the microphone reports "denied".
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/bootstrap.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/features/chat/chat_api.dart';
import 'package:viaggio/features/games/build_sentence_game.dart';
import 'package:viaggio/features/games/fill_blank_game.dart';
import 'package:viaggio/features/reminders/reminder_scheduler.dart';
import 'package:viaggio/features/shell/app_shell.dart';
import 'package:viaggio/firebase_options.dart';

class _NoPromptReminders implements ReminderScheduler {
  @override
  Future<bool> schedule(
    TimeOfDay time, {
    List<String> lines = gattoReminderLines,
  }) async => true;

  @override
  Future<void> cancel() async {}

  @override
  Future<String> localTimezone() async => 'Europe/Rome';
}

class _NoMic implements MicPermission {
  @override
  Future<bool> request() async => false;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('day-1 walkthrough', (tester) async {
    var stepNo = 0;
    final failures = <String>[];

    Future<void> frames(Duration d) async {
      final sw = Stopwatch()..start();
      while (sw.elapsed < d) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await tester.pump();
      }
    }

    String visibleTexts() => tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
        .where((s) => s.trim().isNotEmpty)
        .take(40)
        .join(' | ');

    Future<bool> waitFor(
      Finder f, {
      Duration timeout = const Duration(seconds: 30),
    }) async {
      final sw = Stopwatch()..start();
      while (sw.elapsed < timeout) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await tester.pump();
        if (f.evaluate().isNotEmpty) {
          // ignore: avoid_print
          print(
            'WAIT ok ${f.describeMatch(Plurality.one)} '
            'after ${sw.elapsedMilliseconds} ms',
          );
          return true;
        }
      }
      // ignore: avoid_print
      print('WAIT TIMEOUT for $f; visible: ${visibleTexts()}');
      return false;
    }

    Future<void> must(Finder f, {Duration? timeout}) async {
      final ok = await waitFor(
        f,
        timeout: timeout ?? const Duration(seconds: 30),
      );
      if (!ok) fail('Timed out waiting for $f. Visible: ${visibleTexts()}');
    }

    // Pause so the screenshot loop catches the screen, then print a marker.
    Future<void> step(String name) async {
      await frames(const Duration(milliseconds: 1200));
      stepNo++;
      final n = stepNo.toString().padLeft(2, '0');
      // ignore: avoid_print
      print('STEP $n $name @${DateTime.now().millisecondsSinceEpoch}');
      // ignore: avoid_print
      print('TEXTS $n ${visibleTexts()}');
      await frames(const Duration(milliseconds: 2000));
    }

    Future<void> tap(Finder f) async {
      await must(f);
      await tester.ensureVisible(f.first);
      await tester.pump();
      await tester.tap(f.first, warnIfMissed: false);
      await tester.pump();
    }

    Finder tab(String label) => find.descendant(
      of: find.byType(GattoTabBar),
      matching: find.text(label),
    );

    Finder keyPrefix(String prefix) => find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith(prefix),
    );

    Finder keyIn(Set<String> keys) => find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          keys.contains((w.key! as ValueKey<String>).value),
    );

    // Fresh anonymous user so onboarding starts from the beginning (the
    // Firebase session can survive an app uninstall in the keychain).
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    await FirebaseAuth.instance.signOut();

    final launched = DateTime.now();
    await tester.pumpWidget(
      GattoRoot(
        start: () => bootstrap(const FirebaseBootstrapServices()),
        extraOverrides: [
          reminderSchedulerProvider.overrideWithValue(_NoPromptReminders()),
          micPermissionProvider.overrideWithValue(_NoMic()),
        ],
      ),
    );

    // ---------------- Onboarding ----------------
    await must(
      find.byKey(const ValueKey('screen-onboarding')),
      timeout: const Duration(seconds: 60),
    );
    // ignore: avoid_print
    print(
      'TIMING onboarding visible after '
      '${DateTime.now().difference(launched).inMilliseconds} ms',
    );
    await step('onboarding-greeting');

    await tester.enterText(find.byType(TextField), 'Emre');
    await step('onboarding-name-typed');
    await tap(find.widgetWithText(FilledButton, 'Send'));
    await must(find.widgetWithText(ActionChip, 'Culture and art'));
    await step('onboarding-reason');
    await tap(find.widgetWithText(ActionChip, 'Culture and art'));

    await must(find.widgetWithText(FilterChip, 'Food'));
    await tap(find.widgetWithText(FilterChip, 'Food'));
    await tap(find.widgetWithText(FilterChip, 'History'));
    await step('onboarding-interests');
    await tap(find.widgetWithText(FilledButton, 'Done'));

    // Level test as a beginner: knows only "ciao" and "grazie".
    await must(find.byKey(const ValueKey('level-word')));
    await step('onboarding-level-test');
    for (var i = 0; i < 30; i++) {
      final word = tester
          .widget<Text>(find.byKey(const ValueKey('level-word')))
          .data;
      final known = word == 'ciao' || word == 'grazie';
      await tap(
        known
            ? find.widgetWithText(FilledButton, 'I know it')
            : find.widgetWithText(OutlinedButton, 'Not sure'),
      );
      await frames(const Duration(milliseconds: 150));
      if (i == 14) await step('onboarding-level-test-halfway');
    }

    await must(find.widgetWithText(ActionChip, '10 min'));
    await step('onboarding-minutes');
    await tap(find.widgetWithText(ActionChip, '10 min'));
    await must(find.widgetWithText(ActionChip, '19:00'));
    await step('onboarding-reminder');
    await tap(find.widgetWithText(ActionChip, '19:00'));
    await must(find.widgetWithText(FilledButton, "Let's go"));
    await step('onboarding-finish');
    await tap(find.widgetWithText(FilledButton, "Let's go"));

    // ---------------- Course ----------------
    final courseAt = DateTime.now();
    await must(
      find.byKey(const ValueKey('lesson-step-listen')),
      timeout: const Duration(seconds: 45),
    );
    // ignore: avoid_print
    print(
      'TIMING day-1 steps visible '
      '${DateTime.now().difference(courseAt).inMilliseconds} ms after save',
    );
    await step('course-day1');

    // ---------------- Story ----------------
    await tap(find.byKey(const ValueKey('lesson-step-listen')));
    await must(find.byKey(const ValueKey('screen-story')));
    final storyAt = DateTime.now();
    await must(
      find.byKey(const ValueKey('story-done')),
      timeout: const Duration(seconds: 30),
    );
    // ignore: avoid_print
    print(
      'TIMING story loaded in '
      '${DateTime.now().difference(storyAt).inMilliseconds} ms',
    );
    await frames(const Duration(seconds: 3)); // cover image
    await step('story-top');
    if (await waitFor(
      keyPrefix('word-'),
      timeout: const Duration(seconds: 5),
    )) {
      final words = keyPrefix('word-');
      await tester.ensureVisible(words.first);
      await frames(const Duration(milliseconds: 400));
      await step('story-text');
      await tester.tap(words.first, warnIfMissed: false);
      await must(find.text('Add to cards'));
      await step('story-word-sheet');
      await tester.tapAt(const Offset(200, 120)); // modal barrier
      await frames(const Duration(milliseconds: 800));
    } else {
      failures.add('No tappable story word found');
    }
    if (find.text('Show translation').evaluate().isNotEmpty) {
      await tap(find.text('Show translation'));
      await frames(const Duration(milliseconds: 400));
      await step('story-translation');
    }
    await tester.ensureVisible(find.byKey(const ValueKey('story-done')));
    await frames(const Duration(milliseconds: 400));
    await step('story-end');
    await tap(find.byKey(const ValueKey('story-done')));
    await must(find.byKey(const ValueKey('screen-course')));
    await step('course-after-story');

    // ---------------- Notice ----------------
    // Only days with notice content have the step; Say is locked until then.
    final notice = find.byKey(const ValueKey('lesson-step-notice'));
    if (notice.evaluate().isNotEmpty) {
      await tap(notice);
      await must(find.byKey(const ValueKey('notice-done')));
      await step('notice');
      await tap(find.text('Show the rule'));
      await must(find.byKey(const ValueKey('notice-rule')));
      await step('notice-rule');
      await tap(find.byKey(const ValueKey('notice-done')));
      await must(find.byKey(const ValueKey('screen-course')));
    }

    // ---------------- Game ----------------
    await tap(find.byKey(const ValueKey('lesson-step-say')));
    await must(keyPrefix('match-image-'), timeout: const Duration(seconds: 30));
    await step('game-word-match');
    final ids = tester
        .widgetList(keyPrefix('match-image-'))
        .map(
          (w) => (w.key! as ValueKey<String>).value.substring(
            'match-image-'.length,
          ),
        )
        .toList();
    // ignore: avoid_print
    print('GAME items: $ids');
    // One deliberate miss to show the "wrong" state.
    if (ids.length > 1) {
      await tap(find.byKey(ValueKey('match-image-${ids[0]}')));
      await tap(find.byKey(ValueKey('match-word-${ids[1]}')));
      await frames(const Duration(milliseconds: 150));
      await step('game-wrong-pick');
      await frames(const Duration(milliseconds: 600));
    }
    for (var i = 0; i < ids.length; i++) {
      await tap(find.byKey(ValueKey('match-image-${ids[i]}')));
      await tap(find.byKey(ValueKey('match-word-${ids[i]}')));
      await frames(const Duration(milliseconds: 200));
      if (i == ids.length ~/ 2) await step('game-half-matched');
    }

    // Optional listen round: try options until the question advances.
    if (await waitFor(
      keyPrefix('listen-option-'),
      timeout: const Duration(seconds: 3),
    )) {
      await step('game-listen-round');
      for (var q = 0; q < 20; q++) {
        if (find.byKey(const ValueKey('game-result')).evaluate().isNotEmpty) {
          break;
        }
        final options = tester
            .widgetList(keyPrefix('listen-option-'))
            .map((w) => w.key!)
            .toList();
        if (options.isEmpty) break;
        final before = visibleTexts();
        for (final k in options) {
          if (find.byKey(k).evaluate().isEmpty) break;
          await tester.tap(find.byKey(k), warnIfMissed: false);
          await frames(const Duration(milliseconds: 700));
          if (visibleTexts() != before) break;
        }
      }
    }
    // Days with patterns go on to the speaking ladder, then one production
    // game per pattern. The mic is denied, so the ladder asks for typing;
    // an empty answer still moves on.
    final ladder = find.byKey(const ValueKey('speaking-ladder'));
    if (await waitFor(ladder, timeout: const Duration(seconds: 3))) {
      await step('game-speaking-ladder');
      for (var i = 0; i < 80 && ladder.evaluate().isNotEmpty; i++) {
        final action = keyIn(const {
          'ladder-next',
          'ladder-check',
          'ladder-reveal',
        });
        await must(action);
        await tap(action);
        await frames(const Duration(milliseconds: 300));
      }
      final fill = find.byType(FillBlankGame);
      final build = find.byType(BuildSentenceGame);
      for (var i = 0; i < 20; i++) {
        if (fill.evaluate().isNotEmpty) {
          final game = tester.widget<FillBlankGame>(fill);
          final word = game.pattern.italian.split(' ')[game.blankIndex];
          await tap(find.widgetWithText(OutlinedButton, splitWord(word).$2));
        } else if (build.evaluate().isNotEmpty) {
          final game = tester.widget<BuildSentenceGame>(build);
          for (final word in game.pattern.italian.split(' ')) {
            await tap(find.byKey(ValueKey('tile-$word')));
          }
          await tap(find.widgetWithText(FilledButton, 'Check'));
        } else {
          break;
        }
        await frames(const Duration(milliseconds: 300));
      }
    }
    await must(find.byKey(const ValueKey('game-result')));
    await step('game-result');

    await tap(find.byKey(const ValueKey('game-continue')));

    // ---------------- Review ----------------
    await must(find.byKey(const ValueKey('screen-review')));
    var graded = 0;
    for (var i = 0; i < 40; i++) {
      final ok = await waitFor(
        keyIn(const {'card-front', 'review-done', 'celebration'}),
        timeout: const Duration(seconds: 30),
      );
      if (!ok) break;
      if (find.byKey(const ValueKey('card-front')).evaluate().isEmpty) break;
      if (graded == 0) await step('review-card-front');
      await tester.tap(find.byKey(const ValueKey('card-front')));
      await must(find.byKey(const ValueKey('grade-good')));
      if (graded == 0) await step('review-card-back');
      await tester.tap(find.byKey(const ValueKey('grade-good')));
      graded++;
      await frames(const Duration(milliseconds: 300));
    }
    // ignore: avoid_print
    print('REVIEW graded $graded cards');
    await must(keyIn(const {'celebration', 'review-done'}));
    await step('review-complete');
    // "Later" when the lesson has a scene, else the only button.
    await tap(
      keyIn(const {'lesson-later', 'celebration-continue', 'review-done'}),
    );
    await frames(const Duration(seconds: 2));
    await step('course-day-complete');

    // ---------------- Chat ----------------
    await tap(tab('Speak'));
    await must(find.byKey(const ValueKey('screen-speak')));
    await step('speak');
    await tap(find.byKey(const ValueKey('talk-with-gatto')));
    await must(find.byKey(const ValueKey('screen-chat')));
    await step('chat-calling');
    final chatAt = DateTime.now();
    final gotError = await waitFor(
      find.byKey(const ValueKey('chat-error')),
      timeout: const Duration(seconds: 60),
    );
    // ignore: avoid_print
    print(
      'TIMING chat error after '
      '${DateTime.now().difference(chatAt).inMilliseconds} ms '
      '(got=$gotError)',
    );
    await step('chat-error');
    if (!gotError) failures.add('Chat did not show the error notice');
    // The error notice has no end button: leave by the back button.
    await tap(find.byKey(const ValueKey('chat-close')));
    await must(
      find.byKey(const ValueKey('screen-speak')),
      timeout: const Duration(seconds: 20),
    );

    // ---------------- Tabs ----------------
    await tap(tab('Keep'));
    await frames(const Duration(seconds: 2));
    await step('keep');
    await tap(tab('Course'));
    await frames(const Duration(seconds: 2));
    await step('course');
    await tap(find.byKey(const ValueKey('open-profile')));
    await frames(const Duration(seconds: 2));
    await step('me');

    // ignore: avoid_print
    print('WALKTHROUGH DONE failures=$failures');
    expect(failures, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 15)));
}
