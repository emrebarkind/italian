import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The story paragraph (StoryBody's text).
RenderParagraph storyParagraph(WidgetTester t) => t.renderObject(
  find
      .descendant(
        of: find.byKey(const ValueKey('story-text')),
        matching: find.byType(RichText),
      )
      .first,
);

/// Global rect of [sub] in the story paragraph; [after] picks the first
/// [sub] that comes after that text.
Rect storyTextRect(WidgetTester t, String sub, {String? after}) {
  final p = storyParagraph(t);
  final plain = p.text.toPlainText();
  final from = after == null ? 0 : plain.indexOf(after) + after.length;
  final i = plain.indexOf(sub, from);
  expect(i, isNonNegative, reason: '"$sub" is not in the story');
  final r = p
      .getBoxesForSelection(
        TextSelection(baseOffset: i, extentOffset: i + sub.length),
      )
      .map((b) => b.toRect())
      .reduce((a, b) => a.expandToInclude(b));
  return MatrixUtils.transformRect(p.getTransformTo(null), r);
}

/// Scrolls the story so [sub] is inside its viewport.
Future<Rect> revealStoryText(
  WidgetTester t,
  String sub, {
  String? after,
}) async {
  final scrollable = find
      .ancestor(
        of: find.byKey(const ValueKey('story-text')),
        matching: find.byType(Scrollable),
      )
      .first;
  final viewport = t.getRect(scrollable);
  var r = storyTextRect(t, sub, after: after);
  if (r.bottom > viewport.bottom - 24 || r.top < viewport.top) {
    final position = t.state<ScrollableState>(scrollable).position;
    position.jumpTo(position.pixels + r.center.dy - viewport.center.dy);
    await t.pump();
    r = storyTextRect(t, sub, after: after);
  }
  return r;
}

/// Taps the word [word] of the story.
Future<void> tapStoryWord(WidgetTester t, String word, {String? after}) async {
  await t.tapAt((await revealStoryText(t, word, after: after)).center);
  await t.pumpAndSettle();
}

/// Long-presses [word], which selects its sentence.
Future<void> pressStorySentence(
  WidgetTester t,
  String word, {
  String? after,
}) async {
  await t.longPressAt((await revealStoryText(t, word, after: after)).center);
  await t.pumpAndSettle();
}
