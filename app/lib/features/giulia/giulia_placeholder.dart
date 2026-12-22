import 'package:material_ui/material_ui.dart';

/// Stand-in for the Giulia avatar until Task 12 provides `GiuliaAvatar`.
class GiuliaPlaceholder extends StatelessWidget {
  const GiuliaPlaceholder({super.key, this.size = 36});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Giulia',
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
