import 'package:material_ui/material_ui.dart';

/// Gatto drawn in code: shown by [GattoAvatar] when no Rive file or PNG
/// for the mood is bundled.
class GattoPlaceholder extends StatelessWidget {
  const GattoPlaceholder({super.key, this.size = 36});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Gatto',
      child: ExcludeSemantics(
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: scheme.primary,
          ),
          child: Text(
            'G',
            style: TextStyle(
              fontFamily: 'Fraunces',
              fontWeight: FontWeight.w700,
              fontSize: size * 0.5,
              color: scheme.onPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
