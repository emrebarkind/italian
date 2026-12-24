final RegExp _marker = RegExp(r'\[\[([^\[\]|]+)\|([^\[\]|]+)\]\]');
final RegExp _sentenceEnd = RegExp(r'(?<=[.!?…])\s+');

/// Up to [max] sentences of a story that contain a marked word, as plain
/// text (markers replaced by their surface), in story order. The Notice
/// step shows them as examples to look at.
List<String> noticeExamples(String body, {int max = 3}) => body
    .split(_sentenceEnd)
    .where((s) => _marker.hasMatch(s))
    .map((s) => s.replaceAllMapped(_marker, (m) => m[2]!).trim())
    .where((s) => s.isNotEmpty)
    .take(max)
    .toList();
