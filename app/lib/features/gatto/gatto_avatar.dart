import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'gatto_mood.dart';
import 'gatto_placeholder.dart';
import 'gatto_rive_view.dart';

export 'gatto_mood.dart';

/// Checks (and caches) whether an asset exists in a bundle. Never throws.
class GattoAssets {
  GattoAssets([AssetBundle? bundle]) : bundle = bundle ?? rootBundle;

  static final shared = GattoAssets();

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

String gattoStateImage(GattoMood mood) =>
    'assets/gatto/states/${mood.name}.png';

/// Gatto, the yellow cat guide. Falls back: Rive file -> static PNG for the mood ->
/// [GattoPlaceholder]. Missing assets never throw.
class GattoAvatar extends StatefulWidget {
  const GattoAvatar({
    super.key,
    required this.mood,
    this.size = 160,
    this.assets,
    this.animate = true,
    this.riveViewBuilder = defaultGattoRiveViewBuilder,
  });

  final GattoMood mood;
  final double size;

  /// When false the Rive layer is skipped (static PNG, then placeholder).
  /// Use for avatars that do not need to animate, to avoid many live Rive
  /// instances.
  final bool animate;

  /// Asset lookup; tests inject a fake bundle.
  final GattoAssets? assets;

  /// Seam around the Rive runtime; tests inject a fake.
  final GattoRiveViewBuilder riveViewBuilder;

  @override
  State<GattoAvatar> createState() => _GattoAvatarState();
}

class _GattoAvatarState extends State<GattoAvatar> {
  bool _riveFailed = false;

  GattoAssets get _assets => widget.assets ?? GattoAssets.shared;

  @override
  Widget build(BuildContext context) {
    final Widget child = (_riveFailed || !widget.animate) ? _image() : _rive();
    return Semantics(
      label: 'Gatto',
      child: ExcludeSemantics(
        child: SizedBox(width: widget.size, height: widget.size, child: child),
      ),
    );
  }

  Widget _rive() => FutureBuilder<bool>(
    future: _assets.exists(gattoRiveAsset),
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
    final path = gattoStateImage(widget.mood);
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

  Widget _placeholder() => Center(
    child: GattoPlaceholder(size: widget.size, mood: widget.mood),
  );
}
