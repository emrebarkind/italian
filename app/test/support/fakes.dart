import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/data/content_repository.dart';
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
    Set<int>? failDays,
    Set<int>? notApprovedDays,
  }) : failDays = failDays ?? {},
       notApprovedDays = notApprovedDays ?? {};

  final List<Region>? regionList;
  final Story? Function(Story base)? storyOverride;
  final bool dropGame;
  final Game? gameOverride;

  /// While true, `day()` throws like an offline fetch.
  bool failDay;

  /// Day numbers that fail like an offline fetch.
  final Set<int> failDays;

  /// Day numbers Sanity reports as not approved (authoritative null).
  final Set<int> notApprovedDays;
  int dayCalls = 0;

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

  @override
  Future<Day> day(String regionId, int number) async {
    dayCalls++;
    if (failDay || failDays.contains(number)) {
      throw const ContentUnavailable('offline');
    }
    if (notApprovedDays.contains(number)) {
      throw const ContentNotApproved('not approved');
    }
    final json = _fixture..['number'] = number;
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
    );
  }
}

/// Records calls; position/playing are driven by the test.
class FakeNarrationPlayer implements NarrationPlayer {
  final positions = StreamController<Duration>.broadcast();
  final playing = StreamController<bool>.broadcast();
  final calls = <String>[];
  double speed = 1.0;
  bool throwOnLoad = false;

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
  Future<void> setSpeed(double s) async {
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
    List<String> lines = giuliaReminderLines,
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
