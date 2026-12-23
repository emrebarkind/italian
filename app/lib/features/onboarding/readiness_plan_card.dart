import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../domain/user/readiness_plan.dart';
import 'onboarding_kit.dart';

/// The post-win plan: one headline, one focus line, one way forward.
///
/// Continue fires once: a quick double tap cannot advance twice while the
/// next screen (or the paywall) is on its way.
class ReadinessPlanCard extends StatefulWidget {
  const ReadinessPlanCard({
    super.key,
    required this.plan,
    required this.onContinue,
    this.busy = false,
  });

  final ReadinessPlan plan;
  final VoidCallback onContinue;
  final bool busy;

  @override
  State<ReadinessPlanCard> createState() => _ReadinessPlanCardState();
}

class _ReadinessPlanCardState extends State<ReadinessPlanCard> {
  bool _continued = false;

  @override
  void didUpdateWidget(ReadinessPlanCard old) {
    super.didUpdateWidget(old);
    // A failed save turns busy off again: let the learner retry.
    if (old.busy && !widget.busy) _continued = false;
  }

  void _continue() {
    if (_continued) return;
    setState(() => _continued = true);
    widget.onContinue();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final disabled = widget.busy || _continued;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              OnboardingSpace.md,
              OnboardingSpace.xl,
              OnboardingSpace.md,
              OnboardingSpace.md,
            ),
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: StepBadge('Your plan'),
              ),
              const SizedBox(height: OnboardingSpace.sm),
              Text(
                widget.plan.headline,
                style: const TextStyle(
                  fontSize: 28,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: OnboardingSpace.lg),
              ShadAlert(
                key: const ValueKey('readiness-focus'),
                icon: const Icon(LucideIcons.target),
                description: Text(
                  widget.plan.focus,
                  style: theme.textTheme.p.copyWith(fontSize: 16),
                ),
              ),
            ],
          ),
        ),
        PinnedActions(
          children: [
            OnboardingButton(
              key: const ValueKey('readiness-continue'),
              label: 'Continue',
              onPressed: disabled ? null : _continue,
            ),
          ],
        ),
      ],
    );
  }
}
