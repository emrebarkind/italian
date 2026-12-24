import 'package:material_ui/material_ui.dart';

import '../app/gatto_colors.dart';
import 'gatto_button.dart';
import 'gatto_stage.dart';

/// The moments apps usually skip: empty, loading and error. Gatto hosts
/// each one, says what happened in plain words and offers one way forward.
class GattoStateView extends StatelessWidget {
  const GattoStateView({
    super.key,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.actionKey,
    this.loading = false,
    this.compact = false,
  });

  /// "One moment…" with Gatto and a progress bar.
  const GattoStateView.loading({super.key, this.title = 'One moment…'})
    : message = null,
      actionLabel = null,
      onAction = null,
      actionKey = null,
      loading = true,
      compact = false;

  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Key? actionKey;
  final bool loading;

  /// A smaller Gatto, for states inside a card or a list.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(GattoSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GattoPortrait(size: compact ? 88 : 132),
            const SizedBox(height: GattoSpace.xl),
            Text(
              title,
              textAlign: TextAlign.center,
              style: compact ? text.titleLarge : text.headlineSmall,
            ),
            if (message != null) ...[
              const SizedBox(height: GattoSpace.sm),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: text.bodyLarge?.copyWith(color: c.textMuted),
              ),
            ],
            if (loading) ...[
              const SizedBox(height: GattoSpace.xl),
              const SizedBox(
                width: 120,
                child: ClipRRect(
                  borderRadius: BorderRadius.all(Radius.circular(4)),
                  child: LinearProgressIndicator(minHeight: 6),
                ),
              ),
            ],
            if (actionLabel != null) ...[
              const SizedBox(height: GattoSpace.xl),
              GattoButton(
                key: actionKey,
                label: actionLabel!,
                onPressed: onAction,
                expand: false,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
