import 'package:meta/meta.dart';

/// What the post-win screen promises: a one-line plan and what it focuses on.
@immutable
class ReadinessPlan {
  const ReadinessPlan({required this.headline, required this.focus});
  final String headline;
  final String focus;
}

ReadinessPlan buildReadinessPlan({required int dailyMinutes}) => ReadinessPlan(
  headline: 'Your Italian plan · $dailyMinutes min/day',
  focus: 'Focus: everyday phrases you can use right away.',
);
