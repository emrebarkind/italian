import '../../data/user_repository.dart';
import '../content/models.dart';
import 'daily_flow.dart';
import 'region_progress.dart';

enum SceneAccess {
  /// The stop's lesson is not finished yet.
  locked,

  /// Open and not played.
  fresh,

  /// Played before; open to play again.
  played,
}

/// Whether the scene of the day with progress [p] can be played. Finishing
/// the lesson opens it. A scene an old record names as played stays open.
SceneAccess sceneAccess(DayProgress? p) {
  if (p == null) return SceneAccess.locked;
  if (scenePlayed(p.doneSteps)) return SceneAccess.played;
  return p.completedAtLocal != null || p.doneSteps.contains(FlowStep.keep)
      ? SceneAccess.fresh
      : SceneAccess.locked;
}

/// A stop's scene, as Speak lists it.
typedef CourseScene = ({CourseStop stop, String dayId, SceneAccess access});

/// The scenes of [stops] in the order Speak shows them: fresh ones first,
/// then played ones, both with the newest stop on top, then the locked ones
/// in course order. Stops without a scene are left out.
List<CourseScene> courseScenes(
  String regionId,
  List<CourseStop> stops,
  Map<String, DayProgress> progress,
) {
  final scenes = <CourseScene>[
    for (final stop in stops)
      if (stop.hasScene)
        (
          stop: stop,
          dayId: dayIdFor(regionId, stop.number),
          access: sceneAccess(progress[dayIdFor(regionId, stop.number)]),
        ),
  ]..sort((a, b) => a.stop.number.compareTo(b.stop.number));
  Iterable<CourseScene> having(SceneAccess access) =>
      scenes.where((s) => s.access == access);
  return [
    ...having(SceneAccess.fresh).toList().reversed,
    ...having(SceneAccess.played).toList().reversed,
    ...having(SceneAccess.locked),
  ];
}
