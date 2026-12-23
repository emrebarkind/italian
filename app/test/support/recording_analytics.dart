import 'package:viaggio/data/analytics.dart';

/// Records every event instead of sending it.
class RecordingAnalytics extends Analytics {
  final events = <({String name, Map<String, Object> params})>[];
  final userProperties = <Map<String, Object>>[];

  @override
  Future<void> applyUserProperties(Map<String, Object> properties) async {
    userProperties.add(properties);
  }

  @override
  Future<void> log(String name, Map<String, Object> params) async {
    events.add((name: name, params: params));
  }

  List<Map<String, Object>> named(String name) => [
    for (final e in events)
      if (e.name == name) e.params,
  ];
}
