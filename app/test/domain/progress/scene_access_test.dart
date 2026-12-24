import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/domain/progress/daily_flow.dart';
import 'package:viaggio/domain/progress/scene_access.dart';

CourseStop _stop(int n, {bool hasScene = true}) => CourseStop(
  number: n,
  theme: 'Theme $n',
  hasNotice: true,
  lessonReady: true,
  hasScene: hasScene,
);

void main() {
  final finished = DateTime(2026, 12, 21, 20);

  group('sceneAccess', () {
    test('an unfinished lesson keeps its scene locked', () {
      expect(sceneAccess(null), SceneAccess.locked);
      expect(sceneAccess(const DayProgress(started: true)), SceneAccess.locked);
      expect(
        sceneAccess(
          const DayProgress(
            doneSteps: {FlowStep.listen, FlowStep.notice, FlowStep.say},
          ),
        ),
        SceneAccess.locked,
      );
    });

    test('a finished lesson, or its last step alone, opens the scene', () {
      expect(
        sceneAccess(DayProgress(completedAtLocal: finished)),
        SceneAccess.fresh,
      );
      expect(
        sceneAccess(const DayProgress(doneSteps: {FlowStep.keep})),
        SceneAccess.fresh,
      );
    });

    test('a played scene is played, even in an old unfinished record', () {
      expect(
        sceneAccess(
          DayProgress(
            completedAtLocal: finished,
            doneSteps: const {FlowStep.keep, FlowStep.use},
          ),
        ),
        SceneAccess.played,
      );
      expect(
        sceneAccess(const DayProgress(doneSteps: {FlowStep.use})),
        SceneAccess.played,
      );
    });
  });

  test('scenes: fresh newest first, then played, then locked in order', () {
    const played = DayProgress(doneSteps: {FlowStep.keep, FlowStep.use});
    const fresh = DayProgress(doneSteps: {FlowStep.keep});
    final scenes = courseScenes(
      'rome',
      [for (var n = 1; n <= 7; n++) _stop(n, hasScene: n != 6)],
      const {'rome-1': fresh, 'rome-2': played, 'rome-3': fresh},
    );
    expect(
      [for (final s in scenes) (s.stop.number, s.access)],
      [
        (3, SceneAccess.fresh),
        (1, SceneAccess.fresh),
        (2, SceneAccess.played),
        (4, SceneAccess.locked),
        (5, SceneAccess.locked),
        (7, SceneAccess.locked),
      ],
    );
  });
}
