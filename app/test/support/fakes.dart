import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/data/content_repository.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/assessment/unit_exam.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay;
import 'package:viaggio/features/reminders/reminder_scheduler.dart';
import 'package:viaggio/features/story/narration_controller.dart';

/// Content repository backed by `test/fixtures/rome_day1.json`. Every Rome day
/// number returns the same content with its own `number`.
class FakeContentRepository implements ContentRepository {
  FakeContentRepository({
    this.regionList,
    this.storyOverride,
    this.dropGame = false,
    this.gameOverride,
    this.failDay = false,
    this.wordsWithoutMedia = false,
    this.withNotice = false,
    this.withBridge = true,
    this.patterns,
    this.exam,
    this.stops,
    Set<int>? failDays,
    Set<int>? notApprovedDays,
  }) : failDays = failDays ?? {},
       notApprovedDays = notApprovedDays ?? {};

  final List<Region>? regionList;
  final Story? Function(Story base)? storyOverride;
  final bool dropGame;
  final Game? gameOverride;

  /// Strips `audioUrl` and `imageUrl` from every word, like live day 1.
  final bool wordsWithoutMedia;

  /// Keeps the fixture's notice and patterns (five-step day). Off by
  /// default: most tests use a day without a Notice step.
  final bool withNotice;

  /// With [withNotice], keeps the fixture's Notice bridge too.
  final bool withBridge;

  /// The day's patterns, whatever [withNotice] says.
  final List<LessonPattern>? patterns;

  /// The approved unit exam; null means none is approved.
  final UnitExam? exam;

  /// What `course()` returns; null builds the stops from the fixture days.
  List<CourseStop>? stops;

  /// While true, `day()` and `course()` throw like an offline fetch.
  bool failDay;

  /// Day numbers that fail like an offline fetch.
  final Set<int> failDays;

  /// Day numbers Sanity reports as not approved (authoritative null).
  final Set<int> notApprovedDays;
  int dayCalls = 0;
  int courseCalls = 0;

  Map<String, dynamic> get _fixture =>
      (jsonDecode(File('test/fixtures/rome_day1.json').readAsStringSync())
              as Map<String, dynamic>)['result']
          as Map<String, dynamic>;

  @override
  Future<List<Region>> regions() async =>
      regionList ??
      const [
        Region(id: 'rome', name: 'Rome', order: 1, cefr: 'A0', isOpen: true),
        Region(
          id: 'tuscany',
          name: 'Tuscany',
          order: 2,
          cefr: 'A1',
          isOpen: false,
        ),
      ];

  /// [stops] when given, else stops 1-7, each as its `day()` would load;
  /// not-approved days are left out and an offline day fails the whole call.
  @override
  Future<List<CourseStop>> course(String regionId) async {
    courseCalls++;
    if (failDay) throw const ContentUnavailable('offline');
    final given = this.stops;
    if (given != null) {
      if (given.isEmpty) throw const ContentNotApproved('no approved days');
      return given;
    }
    final stops = <CourseStop>[];
    for (var n = 1; n <= 7; n++) {
      if (notApprovedDays.contains(n)) continue;
      final d = _loadDay(regionId, n);
      stops.add(
        CourseStop(
          number: n,
          theme: d.theme,
          sample: d.patterns.firstOrNull,
          hasNotice: d.notice != null,
          lessonReady: d.story != null && d.game != null,
          hasScene: d.chat != null,
        ),
      );
    }
    if (stops.isEmpty) throw const ContentNotApproved('no approved days');
    return stops;
  }

  @override
  Future<UnitExam> unitExam(String regionId) async {
    final e = exam;
    if (e == null || e.regionId != regionId) {
      throw const ContentNotApproved('no exam');
    }
    return e;
  }

  @override
  Future<Day> day(String regionId, int number) async {
    dayCalls++;
    return _loadDay(regionId, number);
  }

  Day _loadDay(String regionId, int number) {
    if (failDay || failDays.contains(number)) {
      throw const ContentUnavailable('offline');
    }
    if (notApprovedDays.contains(number)) {
      throw const ContentNotApproved('not approved');
    }
    final json = _fixture..['number'] = number;
    if (wordsWithoutMedia) {
      for (final w in json['words'] as List) {
        (w as Map<String, dynamic>)
          ..['audioUrl'] = null
          ..['imageUrl'] = null;
      }
    }
    final base = Day.fromJson(json);
    final story = storyOverride == null
        ? base.story
        : storyOverride!(base.story!);
    return Day(
      id: base.id,
      regionId: base.regionId,
      number: number,
      theme: base.theme,
      words: base.words,
      story: story,
      game: dropGame ? null : (gameOverride ?? base.game),
      chat: base.chat,
      grammarFocus: withNotice ? base.grammarFocus : null,
      notice: withNotice ? base.notice : null,
      bridge: withNotice && withBridge ? base.bridge : null,
      patterns: patterns ?? (withNotice ? base.patterns : const []),
    );
  }
}

/// A real (fake-Firestore) repository whose progress stream fails for the
/// first [dayFailures] subscriptions and whose card reads can fail.
class FlakyUserRepository extends UserRepository {
  FlakyUserRepository(
    FakeFirebaseFirestore db, {
    this.dayFailures = 0,
    this.failCards = false,
  }) : super(firestore: db, uid: 'u1');

  int dayFailures;
  bool failCards;

  @override
  Stream<Map<String, DayProgress>> watchDays() {
    if (dayFailures > 0) {
      dayFailures--;
      return Stream.error(Exception('offline'));
    }
    return super.watchDays();
  }

  @override
  Stream<List<StoredCard>> watchCards() =>
      failCards ? Stream.error(Exception('offline')) : super.watchCards();
}

/// Records calls; position/playing are driven by the test.
class FakeNarrationPlayer implements NarrationPlayer {
  final positions = StreamController<Duration>.broadcast();
  final playing = StreamController<bool>.broadcast();
  final calls = <String>[];
  double speed = 1.0;
  bool throwOnLoad = false;
  bool throwOnSpeed = false;

  @override
  Stream<Duration> get positionStream => positions.stream;

  @override
  Stream<bool> get playingStream => playing.stream;

  @override
  Future<void> load(String url) async {
    if (throwOnLoad) throw Exception('offline');
    calls.add('load:$url');
  }

  @override
  Future<void> play() async => calls.add('play');

  @override
  Future<void> pause() async => calls.add('pause');

  @override
  Future<void> seek(Duration position) async =>
      calls.add('seek:${position.inMilliseconds}');

  @override
  Future<void> setSpeed(double s) async {
    if (throwOnSpeed) throw Exception('platform');
    speed = s;
    calls.add('speed:$s');
  }

  @override
  Future<void> dispose() async => calls.add('dispose');
}

/// fake_cloud_firestore snapshots need real event-loop turns, which
/// pumpAndSettle alone does not give.
Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 5; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Records scheduled times; can deny permission or fail outright.
class FakeReminderScheduler implements ReminderScheduler {
  FakeReminderScheduler({this.grant = true, this.throws = false});

  final bool grant;
  final bool throws;
  final scheduled = <String>[];

  @override
  Future<bool> schedule(
    TimeOfDay time, {
    List<String> lines = gattoReminderLines,
  }) async {
    if (throws) throw Exception('platform');
    scheduled.add(formatReminderTime(time));
    return grant;
  }

  @override
  Future<void> cancel() async {}

  @override
  Future<String> localTimezone() async {
    if (throws) throw Exception('platform');
    return 'Europe/Rome';
  }
}
