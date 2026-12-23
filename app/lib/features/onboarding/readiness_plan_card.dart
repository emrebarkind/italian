import 'package:material_ui/material_ui.dart';

import '../../app/region_palette.dart';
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
    final text = Theme.of(context).textTheme;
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
              const Eyebrow('Your plan'),
              const SizedBox(height: OnboardingSpace.sm),
              Text(
                widget.plan.headline,
                style: text.headlineMedium?.copyWith(
                  height: 1.2,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: OnboardingSpace.lg),
              Container(
                key: const ValueKey('readiness-focus'),
                padding: const EdgeInsets.all(OnboardingSpace.md - 4),
                decoration: BoxDecoration(
                  color: AppColors.paperRaised,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.stone),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        color: AppColors.gattoYellowSoft,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.flag_outlined,
                        size: 20,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(width: OnboardingSpace.sm),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          widget.plan.focus,
                          style: text.bodyLarge?.copyWith(height: 1.4),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        PinnedActions(
          children: [
            FilledButton(
              key: const ValueKey('readiness-continue'),
              onPressed: disabled ? null : _continue,
              child: const Text('Continue'),
            ),
          ],
        ),
      ],
    );
  }
}
