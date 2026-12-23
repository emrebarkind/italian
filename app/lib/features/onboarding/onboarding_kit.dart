import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/region_palette.dart';
import '../gatto/gatto_avatar.dart';

/// Shared building blocks for the onboarding screens: warm paper, espresso
/// type and buttons, stone hairlines, one Gatto focal point per screen.
///
/// Spacing follows an 8 pt grid.
abstract final class OnboardingSpace {
  static const xs = 8.0;
  static const sm = 16.0;
  static const md = 24.0;
  static const lg = 32.0;
  static const xl = 48.0;
}

const _ctaHeight = 56.0;
const _ctaShape = StadiumBorder();

/// Button styles replace the theme's label style, so they name the body font.
const onboardingBodyFont = 'Inter';
const _ctaText = TextStyle(
  fontFamily: onboardingBodyFont,
  fontSize: 17,
  fontWeight: FontWeight.w600,
);

/// The onboarding look on top of the app theme: espresso pill buttons,
/// quiet outlined and text buttons, a calm input.
ThemeData onboardingTheme(ThemeData base) {
  final scheme = base.colorScheme.copyWith(
    primary: AppColors.ink,
    onPrimary: AppColors.paper,
  );
  return base.copyWith(
    colorScheme: scheme,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.ink,
        foregroundColor: AppColors.paper,
        disabledBackgroundColor: AppColors.stone,
        disabledForegroundColor: AppColors.inkMuted,
        minimumSize: const Size.fromHeight(_ctaHeight),
        shape: _ctaShape,
        textStyle: _ctaText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.ink,
        backgroundColor: AppColors.paperRaised,
        minimumSize: const Size.fromHeight(_ctaHeight),
        shape: _ctaShape,
        side: const BorderSide(color: AppColors.stone),
        textStyle: _ctaText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.inkMuted,
        minimumSize: const Size.fromHeight(48),
        textStyle: const TextStyle(
          fontFamily: onboardingBodyFont,
          fontSize: 16,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.ink,
      linearTrackColor: AppColors.stone,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: AppColors.paperRaised,
      contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
        borderSide: BorderSide(color: AppColors.stone),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
        borderSide: BorderSide(color: AppColors.ink, width: 1.5),
      ),
    ),
  );
}

/// A slim top progress bar that eases to [value] (0..1).
class OnboardingProgressBar extends StatelessWidget {
  const OnboardingProgressBar({super.key, required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.clamp(0, 1)),
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          key: const ValueKey('onboarding-progress'),
          value: v,
          minHeight: 6,
          backgroundColor: AppColors.stone,
          color: AppColors.ink,
        ),
      ),
    );
  }
}

/// Gatto's turn on a question screen: a small avatar, any lead-in lines in
/// calm secondary type, then the question as the display headline.
class GattoSays extends StatelessWidget {
  const GattoSays({super.key, required this.lines});

  /// Everything Gatto said since the learner's last answer; the last line is
  /// the headline.
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final headline = lines.isEmpty ? '' : lines.last;
    final lead = lines.length > 1 ? lines.sublist(0, lines.length - 1) : [];
    // Long lines step down so they never become a wall of display type.
    final base = headline.length > 140
        ? text.titleLarge
        : headline.length > 90
        ? text.headlineSmall
        : text.headlineMedium;
    final headlineStyle = base?.copyWith(
      height: 1.25,
      fontWeight: FontWeight.w500,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GattoAvatar(mood: GattoMood.talking, size: 56),
        const SizedBox(height: OnboardingSpace.sm),
        for (final l in lead) ...[
          Text(
            l,
            style: text.bodyLarge?.copyWith(
              color: AppColors.inkMuted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: OnboardingSpace.xs),
        ],
        if (lead.isNotEmpty) const SizedBox(height: OnboardingSpace.xs),
        Text(headline, style: headlineStyle),
      ],
    );
  }
}

/// Splits "10 min · Regular" or "Rusty — studied before" into a title and a
/// capitalised subtitle; other labels have no subtitle.
({String title, String? subtitle}) splitChoiceLabel(String label) {
  for (final sep in const [' · ', ' — ']) {
    final i = label.indexOf(sep);
    if (i <= 0) continue;
    final rest = label.substring(i + sep.length).trim();
    if (rest.isEmpty) break;
    return (
      title: label.substring(0, i),
      subtitle: rest[0].toUpperCase() + rest.substring(1),
    );
  }
  return (title: label, subtitle: null);
}

/// A large one-tap option row: a hairline border at rest, an espresso
/// border and a soft yellow wash when selected, and a radio or checkbox
/// mark. Taps give a selection haptic.
class ChoiceCard extends StatelessWidget {
  const ChoiceCard({
    super.key,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.icon,
    this.selected = false,
    this.multiSelect = false,
  });

  /// A card for a "title · subtitle" or "title — subtitle" label.
  factory ChoiceCard.label(
    String label, {
    Key? key,
    required VoidCallback onTap,
    IconData? icon,
    bool selected = false,
    bool multiSelect = false,
  }) {
    final parts = splitChoiceLabel(label);
    return ChoiceCard(
      key: key,
      title: parts.title,
      subtitle: parts.subtitle,
      icon: icon,
      selected: selected,
      multiSelect: multiSelect,
      onTap: onTap,
    );
  }

  final String title;
  final String? subtitle;
  final IconData? icon;
  final bool selected;

  /// Shows a checkbox mark instead of a radio mark.
  final bool multiSelect;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(16);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            constraints: const BoxConstraints(minHeight: 60),
            padding: const EdgeInsets.symmetric(
              horizontal: OnboardingSpace.sm + 4,
              vertical: 14,
            ),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.gattoYellowSoft
                  : AppColors.paperRaised,
              borderRadius: radius,
              border: Border.all(
                color: selected ? AppColors.ink : AppColors.stone,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 22, color: AppColors.ink),
                  const SizedBox(width: OnboardingSpace.sm),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: text.bodyLarge?.copyWith(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: text.bodyMedium?.copyWith(
                            color: AppColors.inkMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: OnboardingSpace.sm),
                _Mark(selected: selected, square: multiSelect),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Mark extends StatelessWidget {
  const _Mark({required this.selected, required this.square});

  final bool selected;
  final bool square;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: selected ? AppColors.ink : Colors.transparent,
        shape: square ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: square ? BorderRadius.circular(7) : null,
        border: Border.all(
          color: selected ? AppColors.ink : AppColors.stone,
          width: 1.5,
        ),
      ),
      child: selected
          ? const Icon(Icons.check, size: 16, color: AppColors.paper)
          : null,
    );
  }
}

/// The thumb zone at the bottom of a screen: pinned actions above the safe
/// area, separated from scrolling content by space, not shadows.
class PinnedActions extends StatelessWidget {
  const PinnedActions({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        OnboardingSpace.md,
        OnboardingSpace.xs,
        OnboardingSpace.md,
        OnboardingSpace.sm,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// A small spaced-out uppercase label above a headline.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color = AppColors.terracotta});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: Theme.of(context).textTheme.labelMedium?.copyWith(
      color: color,
      letterSpacing: 1.4,
      fontWeight: FontWeight.w700,
    ),
  );
}

/// Fades and slides a child in. Taps are ignored until the transition has
/// settled, so a quick second tap can neither act on the screen that is
/// leaving nor land on a button of the one arriving.
Widget onboardingTransition(Widget child, Animation<double> animation) {
  final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
  return AnimatedBuilder(
    animation: animation,
    builder: (context, child) => IgnorePointer(
      ignoring: animation.status != AnimationStatus.completed,
      child: child,
    ),
    child: FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0.04, 0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    ),
  );
}

const onboardingTransitionDuration = Duration(milliseconds: 280);

/// Stacks the incoming child over the outgoing one, both filling the space.
Widget onboardingLayout(Widget? current, List<Widget> previous) =>
    Stack(fit: StackFit.expand, children: [...previous, ?current]);
