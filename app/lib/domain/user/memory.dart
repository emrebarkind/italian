import 'package:meta/meta.dart';

/// A fact Giulia remembered about the user (`users/{uid}/memories/{id}`).
/// Created server-side only; the user may delete it.
@immutable
class Memory {
  const Memory({
    required this.id,
    required this.fact,
    required this.createdAt,
    required this.sourceSessionId,
  });

  final String id;
  final String fact;
  final DateTime createdAt;
  final String sourceSessionId;
}
