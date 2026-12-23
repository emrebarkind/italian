import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../gatto/gatto_avatar.dart';

/// Shared building blocks for the onboarding screens, built on shadcn/ui
/// (`shadcn_ui`): the neutral zinc palette, Inter type, hairline borders and
/// black primary buttons. Gatto is the only spot of brand colour.
///
/// Spacing follows an 8 pt grid.
abstract final class OnboardingSpace {
  static const xs = 8.0;
  static const sm = 16.0;
  static const md = 24.0;
  static const lg = 32.0;
  static const xl = 48.0;
}

/// The body font, bundled with the app (shadcn's own default is Geist).
const onboardingBodyFont = 'Inter';

/// The shadcn theme for onboarding: zinc, light, Inter, 10 px radius.
ShadThemeData onboardingShadTheme() => ShadThemeData(
  brightness: Brightness.light,
  colorScheme: const ShadZincColorScheme.light(),
  radius: const BorderRadius.all(Radius.circular(10)),
  textTheme: ShadTextTheme(family: onboardingBodyFont),
);

/// Puts the shadcn theme (and the mouse plumbing its widgets expect) around
/// [child], without turning the whole app into a ShadApp.
class OnboardingShad extends StatelessWidget {
  const OnboardingShad({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final data = onboardingShadTheme();
    // shadcn text styles carry no colour; plain Text takes the zinc
    // foreground and Inter from here rather than the app's warm theme.
    return ShadTheme(
      data: data,
      child: DefaultTextStyle.merge(
        style: TextStyle(
          color: data.colorScheme.foreground,
          fontFamily: onboardingBodyFont,
        ),
        child: ShadMouseAreaSurface(
          child: ShadMouseCursorProvider(child: child),
        ),
      ),
    );
  }
}

/// The Material theme under onboarding (scaffold, date and time pickers),
/// matched to the shadcn zinc palette.
ThemeData onboardingMaterialTheme(ThemeData base) {
  const cs = ShadZincColorScheme.light();
  return base.copyWith(
    scaffoldBackgroundColor: cs.background,
    textTheme: base.textTheme.apply(
      bodyColor: cs.foreground,
      displayColor: cs.foreground,
    ),
    colorScheme: base.colorScheme.copyWith(
      primary: cs.primary,
      onPrimary: cs.primaryForeground,
      surface: cs.background,
      onSurface: cs.foreground,
      error: cs.destructive,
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
      builder: (context, v, _) => ShadProgress(
        key: const ValueKey('onboarding-progress'),
        value: v,
        minHeight: 6,
      ),
    );
  }
}

/// Gatto's turn on a question screen: a small avatar, any lead-in lines in
/// muted type, then the question as the headline.
class GattoSays extends StatelessWidget {
  const GattoSays({super.key, required this.lines});

  /// Everything Gatto said since the learner's last answer; the last line is
  /// the headline.
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final text = theme.textTheme;
    final headline = lines.isEmpty ? '' : lines.last;
    final lead = lines.length > 1 ? lines.sublist(0, lines.length - 1) : [];
    // Long lines step down so they never become a wall of heading type.
    final headlineStyle = headline.length > 140
        ? text.p.copyWith(
            fontSize: 19,
            height: 1.5,
            fontWeight: FontWeight.w500,
          )
        : headline.length > 90
        ? text.h4.copyWith(fontSize: 22, height: 1.3)
        : text.h3.copyWith(fontSize: 26, height: 1.25);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GattoAvatar(mood: GattoMood.talking, size: 48),
        const SizedBox(height: OnboardingSpace.md),
        for (final l in lead) ...[
          Text(
            l,
            style: text.muted.copyWith(
              fontSize: 16,
              height: 1.5,
              color: theme.colorScheme.mutedForeground,
            ),
          ),
          const SizedBox(height: OnboardingSpace.xs),
        ],
        if (lead.isNotEmpty) const SizedBox(height: OnboardingSpace.xs),
        Text(
          headline,
          style: headlineStyle.copyWith(color: theme.colorScheme.foreground),
        ),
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

/// A large one-tap option row: a shadcn outline item with an optional icon,
/// a title and description, and a chevron (single choice) or a checkbox
/// (multiple choice). Selected rows get a solid foreground border and a muted
/// fill. Taps give a selection haptic.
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

  /// Shows a checkbox instead of a chevron.
  final bool multiSelect;
  final VoidCallback onTap;

  void _tap() {
    HapticFeedback.selectionClick();
    onTap();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final cs = theme.colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: ShadItem.outline(
        onPressed: _tap,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        backgroundColor: selected ? cs.muted : cs.background,
        decoration: ShadDecoration(
          border: ShadBorder.all(
            color: selected ? cs.foreground : cs.border,
            width: selected ? 1.5 : 1,
            radius: theme.radius,
          ),
        ),
        media: icon == null
            ? null
            : ShadItemMedia.icon(child: Icon(icon, size: 18)),
        title: Text(
          title,
          style: theme.textTheme.large.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        description: subtitle == null ? null : Text(subtitle!),
        actions: multiSelect
            ? ExcludeSemantics(
                child: ShadCheckbox(value: selected, onChanged: (_) => _tap()),
              )
            : Icon(
                LucideIcons.chevronRight,
                size: 18,
                color: cs.mutedForeground,
              ),
      ),
    );
  }
}

/// The thumb zone at the bottom of a screen: pinned actions above the safe
/// area.
class PinnedActions extends StatelessWidget {
  const PinnedActions({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        OnboardingSpace.md,
        OnboardingSpace.sm,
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

/// A full-width, large shadcn button: [primary] (black) or ghost.
class OnboardingButton extends StatelessWidget {
  const OnboardingButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.primary = true,
  });

  final String label;

  /// Null disables the button.
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final leading = icon == null ? null : Icon(icon, size: 18);
    // Flexible so a long label ellipsises instead of overflowing the row.
    final child = Flexible(
      child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
    return primary
        ? ShadButton(
            width: double.infinity,
            height: 52,
            size: ShadButtonSize.lg,
            enabled: onPressed != null,
            onPressed: onPressed,
            leading: leading,
            textStyle: const TextStyle(
              fontFamily: onboardingBodyFont,
              fontSize: 16,
            ),
            child: child,
          )
        : ShadButton.ghost(
            width: double.infinity,
            height: 48,
            size: ShadButtonSize.lg,
            enabled: onPressed != null,
            onPressed: onPressed,
            leading: leading,
            foregroundColor: ShadTheme.of(context).colorScheme.mutedForeground,
            textStyle: const TextStyle(
              fontFamily: onboardingBodyFont,
              fontSize: 16,
            ),
            child: child,
          );
  }
}

/// A small label above a headline, as a shadcn badge.
class StepBadge extends StatelessWidget {
  const StepBadge(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => ShadBadge.secondary(child: Text(text));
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
