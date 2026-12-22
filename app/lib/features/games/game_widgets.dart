import 'package:material_ui/material_ui.dart';

import '../../app/region_palette.dart';

/// Network image with a quiet placeholder while loading, on error, or when
/// there is no image yet (content may not have images).
class GameImage extends StatelessWidget {
  const GameImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.aspectRatio = 4 / 3,
    this.fitWidth = false,
  });

  final String? url;
  final BoxFit fit;
  final double aspectRatio;

  /// Size to the image's own height at full width (painting) instead of
  /// filling a box.
  final bool fitWidth;

  @override
  Widget build(BuildContext context) {
    final placeholder = AspectRatio(
      aspectRatio: aspectRatio,
      child: ColoredBox(
        color: Theme.of(context).colorScheme.primaryContainer,
        child: const Center(child: Icon(Icons.image_outlined, size: 32)),
      ),
    );
    if (url == null) return placeholder;
    return Image.network(
      url!,
      fit: fitWidth ? BoxFit.fitWidth : fit,
      width: fitWidth ? double.infinity : null,
      errorBuilder: (_, _, _) => placeholder,
      loadingBuilder: (_, child, progress) =>
          progress == null ? child : placeholder,
    );
  }
}

/// Background for a tappable option in a given feedback state.
Color optionColor(
  BuildContext context, {
  bool wrong = false,
  bool right = false,
  bool selected = false,
}) {
  final scheme = Theme.of(context).colorScheme;
  if (wrong) return const Color(0xFFF3C9C0);
  if (right) return const Color(0xFFCFE3C6);
  if (selected) return scheme.primaryContainer;
  return AppColors.paper;
}
