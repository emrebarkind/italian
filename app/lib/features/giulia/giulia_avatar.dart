import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'giulia_mood.dart';
import 'giulia_placeholder.dart';
import 'giulia_rive_view.dart';

export 'giulia_mood.dart';

/// Checks (and caches) whether an asset exists in a bundle. Never throws.
class GiuliaAssets {
  GiuliaAssets([AssetBundle? bundle]) : bundle = bundle ?? rootBundle;

  static final shared = GiuliaAssets();

  final AssetBundle bundle;
  final Map<String, Future<bool>> _cache = {};

  Future<bool> exists(String path) => _cache.putIfAbsent(path, () async {
    try {
      final data = await bundle.load(path);
      return data.lengthInBytes > 0;
    } catch (_) {
      return false;
    }
  });
}

String giuliaStateImage(GiuliaMood mood) =>
    'assets/giulia/states/${mood.name}.png';

/// Giulia, the guide. Falls back: Rive file -> static PNG for the mood ->
/// [GiuliaPlaceholder]. Missing assets never throw.
class GiuliaAvatar extends StatefulWidget {
  const GiuliaAvatar({
    super.key,
    required this.mood,
    this.size = 160,
    this.assets,
    this.animate = true,
    this.riveViewBuilder = defaultGiuliaRiveViewBuilder,
  });

  final GiuliaMood mood;
  final double size;

  /// When false the Rive layer is skipped (static PNG, then placeholder).
  /// Use for avatars that do not need to animate, to avoid many live Rive
  /// instances.
  final bool animate;

  /// Asset lookup; tests inject a fake bundle.
  final GiuliaAssets? assets;

  /// Seam around the Rive runtime; tests inject a fake.
  final GiuliaRiveViewBuilder riveViewBuilder;

  @override
  State<GiuliaAvatar> createState() => _GiuliaAvatarState();
}

class _GiuliaAvatarState extends State<GiuliaAvatar> {
  bool _riveFailed = false;

  GiuliaAssets get _assets => widget.assets ?? GiuliaAssets.shared;

  @override
  Widget build(BuildContext context) {
    final Widget child = (_riveFailed || !widget.animate) ? _image() : _rive();
    return Semantics(
      label: 'Giulia',
      child: ExcludeSemantics(
        child: SizedBox(width: widget.size, height: widget.size, child: child),
      ),
    );
  }

  Widget _rive() => FutureBuilder<bool>(
    future: _assets.exists(giuliaRiveAsset),
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const SizedBox.shrink();
      }
      if (snap.data != true) return _image();
      return widget.riveViewBuilder(context, widget.mood, () {
        if (mounted) setState(() => _riveFailed = true);
      });
    },
  );

  Widget _image() {
    final path = giuliaStateImage(widget.mood);
    return FutureBuilder<bool>(
      key: ValueKey(path),
      future: _assets.exists(path),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return _placeholder();
        }
        if (snap.data != true) return _placeholder();
        return Image.asset(
          path,
          bundle: _assets.bundle,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => _placeholder(),
        );
      },
    );
  }

  Widget _placeholder() => Center(child: GiuliaPlaceholder(size: widget.size));
}
