import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../app/region_palette.dart';
import '../gatto/gatto_avatar.dart';

/// Shared building blocks for the onboarding screens, following
/// `docs/design.md`: Gatto's yellow on white, near-black ink, chunky
/// buttons, and Gatto as the one who speaks. `shadcn_ui` supplies inputs,
/// cards, rows and badges under a Gatto colour scheme.
///
/// Spacing follows an 8 pt grid.
abstract final class OnboardingSpace {
  static const xs = 8.0;
  static const sm = 16.0;
  static const md = 24.0;
  static const lg = 32.0;
  static const xl = 48.0;
}

/// The one typeface of the interface, bundled with the app.
const onboardingBodyFont = 'Inter';

const _radius = BorderRadius.all(Radius.circular(18));

/// Gatto's colours as a shadcn scheme: yellow is primary, ink is text.
const gattoColorScheme = ShadColorScheme(
  background: Colors.white,
  foreground: AppColors.gattoInk,
  card: Colors.white,
  cardForeground: AppColors.gattoInk,
  popover: Colors.white,
  popoverForeground: AppColors.gattoInk,
  primary: AppColors.gattoYellow,
  primaryForeground: AppColors.gattoInk,
  secondary: Color(0xFFF1EEE7),
  secondaryForeground: AppColors.gattoInk,
  muted: Color(0xFFF6F4EF),
  mutedForeground: Color(0xFF7B756C),
  accent: AppColors.gattoYellowSoft,
  accentForeground: AppColors.gattoInk,
  destructive: AppColors.gattoNose,
  destructiveForeground: Colors.white,
  border: Color(0xFFE6E1D7),
  input: Color(0xFFE6E1D7),
  ring: AppColors.gattoInk,
  selection: AppColors.gattoYellowSoft,
);

ShadThemeData onboardingShadTheme() => ShadThemeData(
  brightness: Brightness.light,
  colorScheme: gattoColorScheme,
  radius: _radius,
  textTheme: ShadTextTheme(family: onboardingBodyFont),
);

/// Puts the Gatto theme (and the mouse plumbing shadcn widgets expect)
/// around [child], without turning the whole app into a ShadApp.
class OnboardingShad extends StatelessWidget {
  const OnboardingShad({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final data = onboardingShadTheme();
    // shadcn text styles carry no colour; plain Text takes ink and Inter
    // from here.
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
/// matched to the Gatto scheme.
ThemeData onboardingMaterialTheme(ThemeData base) {
  const cs = gattoColorScheme;
  return base.copyWith(
    scaffoldBackgroundColor: cs.background,
    textTheme: base.textTheme.apply(
      bodyColor: cs.foreground,
      displayColor: cs.foreground,
    ),
    colorScheme: base.colorScheme.copyWith(
      primary: cs.foreground,
      onPrimary: cs.background,
      surface: cs.background,
      onSurface: cs.foreground,
      error: cs.destructive,
    ),
  );
}

/// A chunky top progress bar that eases to [value] (0..1).
class OnboardingProgressBar extends StatelessWidget {
  const OnboardingProgressBar({super.key, required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.clamp(0, 1)),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutBack,
      builder: (context, v, _) => ShadProgress(
        key: const ValueKey('onboarding-progress'),
        value: v.clamp(0, 1),
        minHeight: 12,
      ),
    );
  }
}

/// Gatto's turn on a question screen. Gatto is the speaker: a large,
/// talking Gatto with the lines in a speech bubble. The last line is the
/// question, set as the headline.
class GattoSays extends StatelessWidget {
  const GattoSays({super.key, required this.lines});

  /// Everything Gatto said since the learner's last answer.
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final cs = ShadTheme.of(context).colorScheme;
    final headline = lines.isEmpty ? '' : lines.last;
    final lead = lines.length > 1 ? lines.sublist(0, lines.length - 1) : [];
    // Long lines step down so they never become a wall of heading type.
    final size = headline.length > 140
        ? 18.0
        : headline.length > 90
        ? 21.0
        : 25.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 4),
          child: GattoAvatar(mood: GattoMood.talking, size: 104),
        ),
        // The bubble's tail, pointing up at Gatto.
        Padding(
          padding: const EdgeInsets.only(left: 44),
          child: CustomPaint(
            size: const Size(22, 12),
            painter: _BubbleTail(cs.accent),
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: cs.accent,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final l in lead) ...[
                Text(
                  l,
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                    color: cs.foreground.withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(height: OnboardingSpace.xs),
              ],
              Text(
                headline,
                style: TextStyle(
                  fontSize: size,
                  height: 1.25,
                  fontWeight: size > 20 ? FontWeight.w800 : FontWeight.w700,
                  letterSpacing: -0.3,
                  color: cs.foreground,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BubbleTail extends CustomPainter {
  const _BubbleTail(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..moveTo(0, size.height)
        ..quadraticBezierTo(size.width * 0.3, size.height * 0.2, 0, 0)
        ..quadraticBezierTo(
          size.width * 0.5,
          size.height * 0.6,
          size.width,
          size.height,
        )
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_BubbleTail old) => old.color != color;
}

/// A big, happy Gatto in a white spotlight, for yellow stage screens (win,
/// review ask), where bare yellow fur would vanish into the background.
class GattoOnStage extends StatelessWidget {
  const GattoOnStage({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 232,
    height: 232,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: Colors.white,
      shape: BoxShape.circle,
    ),
    child: const GattoAvatar(mood: GattoMood.happy, size: 184),
  );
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

/// A large one-tap option row with an optional icon, a title and
/// description, and a chevron (single choice) or a checkbox (multiple
/// choice). Selected rows get an ink border and a soft yellow fill. Taps
/// give a selection haptic.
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
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        backgroundColor: selected ? cs.accent : cs.background,
        decoration: ShadDecoration(
          border: ShadBorder.all(
            color: selected ? cs.foreground : cs.border,
            width: 2,
            radius: theme.radius,
          ),
        ),
        media: icon == null
            ? null
            : ShadItemMedia.icon(
                backgroundColor: selected ? cs.primary : cs.accent,
                borderColor: Colors.transparent,
                child: Icon(icon, size: 18, color: cs.foreground),
              ),
        title: Text(
          title,
          style: TextStyle(
            fontFamily: onboardingBodyFont,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: cs.foreground,
          ),
        ),
        description: subtitle == null ? null : Text(subtitle!),
        actions: multiSelect
            ? ExcludeSemantics(
                child: ShadCheckbox(
                  value: selected,
                  color: cs.foreground,
                  onChanged: (_) => _tap(),
                ),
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

/// How an [OnboardingButton] looks.
enum OnboardingButtonKind {
  /// Yellow with ink text: the one main action on a white screen.
  primary,

  /// White with a stone edge: the other answer.
  secondary,

  /// Ink with white text: the main action on a yellow stage screen.
  dark,

  /// Text only: the quiet way out.
  ghost,
}

/// A chunky, full-width button with a bottom edge that collapses when
/// pressed, so a tap feels like pushing a real key.
class OnboardingButton extends StatefulWidget {
  const OnboardingButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.kind = OnboardingButtonKind.primary,
    this.maxLines = 1,
    this.alignStart = false,
  });

  final String label;

  /// Null disables the button.
  final VoidCallback? onPressed;
  final IconData? icon;
  final OnboardingButtonKind kind;

  /// More than one lets a long label wrap instead of ellipsising.
  final int maxLines;

  /// Left-aligns the label, for answer lists.
  final bool alignStart;

  @override
  State<OnboardingButton> createState() => _OnboardingButtonState();
}

class _OnboardingButtonState extends State<OnboardingButton> {
  static const _edge = 4.0;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    const cs = gattoColorScheme;
    final enabled = widget.onPressed != null;
    final ghost = widget.kind == OnboardingButtonKind.ghost;
    final (Color face, Color edge, Color fg) = !enabled && !ghost
        ? (const Color(0xFFEFECE5), const Color(0xFFDFDACF), cs.mutedForeground)
        : switch (widget.kind) {
            OnboardingButtonKind.primary => (
              cs.primary,
              AppColors.gattoYellowDeep,
              cs.foreground,
            ),
            OnboardingButtonKind.secondary => (
              cs.background,
              const Color(0xFFD9D3C7),
              cs.foreground,
            ),
            OnboardingButtonKind.dark => (
              cs.foreground,
              Colors.black,
              cs.background,
            ),
            OnboardingButtonKind.ghost => (
              Colors.transparent,
              Colors.transparent,
              cs.foreground.withValues(alpha: enabled ? 0.7 : 0.35),
            ),
          };
    final pressed = _down && enabled;
    final outlined = widget.kind == OnboardingButtonKind.secondary && enabled;
    return Semantics(
      button: true,
      enabled: enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapCancel: enabled ? () => setState(() => _down = false) : null,
        onTapUp: enabled ? (_) => setState(() => _down = false) : null,
        onTap: enabled
            ? () {
                HapticFeedback.selectionClick();
                widget.onPressed!();
              }
            : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 70),
          margin: EdgeInsets.only(top: pressed ? _edge : 0),
          padding: EdgeInsets.only(bottom: ghost || pressed ? 0 : _edge),
          decoration: BoxDecoration(color: edge, borderRadius: _radius),
          child: Container(
            constraints: BoxConstraints(minHeight: ghost ? 48 : 54),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              color: face,
              borderRadius: _radius,
              border: outlined ? Border.all(color: edge, width: 2) : null,
            ),
            child: Row(
              mainAxisAlignment: widget.alignStart
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.center,
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, size: 20, color: fg),
                  const SizedBox(width: 10),
                ],
                Flexible(
                  child: Text(
                    widget.label,
                    maxLines: widget.maxLines,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: onboardingBodyFont,
                      fontSize: 17,
                      fontWeight: ghost ? FontWeight.w600 : FontWeight.w700,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A small ink pill above a headline.
class StepBadge extends StatelessWidget {
  const StepBadge(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
    decoration: const BoxDecoration(
      color: AppColors.gattoInk,
      borderRadius: BorderRadius.all(Radius.circular(20)),
    ),
    child: Text(
      text,
      style: const TextStyle(
        fontFamily: onboardingBodyFont,
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: AppColors.gattoYellow,
      ),
    ),
  );
}

/// Fades and slides a child in with a small overshoot. Taps are ignored
/// until the transition has settled, so a quick second tap can neither act
/// on the screen that is leaving nor land on a button of the one arriving.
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
