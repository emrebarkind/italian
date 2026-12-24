import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/gatto_colors.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/ui/gatto_button.dart';
import 'package:viaggio/ui/gatto_state_view.dart';
import 'package:viaggio/ui/voice_dots.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('light and dark tokens pass WCAG AA for text', () {
    for (final c in [GattoColors.light, GattoColors.dark]) {
      expect(_contrast(c.text, c.ground), greaterThan(4.5));
      expect(_contrast(c.textMuted, c.ground), greaterThan(4.5));
      expect(_contrast(c.text, c.surface), greaterThan(4.5));
      expect(_contrast(c.onAction, c.action), greaterThan(4.5));
      expect(_contrast(c.onAccent, c.accent), greaterThan(4.5));
      expect(_contrast(c.onStage, c.stage), greaterThan(4.5));
    }
  });

  test('dark mode is the same theme built from the dark tokens', () {
    final dark = buildTheme(RegionPalette.rome, brightness: Brightness.dark);
    expect(dark.extension<GattoColors>(), GattoColors.dark);
    expect(dark.scaffoldBackgroundColor, GattoColors.dark.ground);
    final light = buildTheme(RegionPalette.rome);
    expect(light.extension<GattoColors>(), GattoColors.light);
  });

  testWidgets('GattoButton fires when enabled, not when disabled', (t) async {
    var taps = 0;
    Future<void> pump(VoidCallback? onPressed) => t.pumpWidget(
      MaterialApp(
        theme: buildTheme(RegionPalette.rome),
        home: Scaffold(
          body: GattoButton(label: 'Start', onPressed: onPressed),
        ),
      ),
    );
    await pump(() => taps++);
    await t.tap(find.text('Start'));
    await t.pumpAndSettle();
    expect(taps, 1);
    expect(
      t.getSize(find.byType(GattoButton)).height,
      greaterThanOrEqualTo(44),
    );
    await pump(null);
    await t.tap(find.text('Start'));
    expect(taps, 1);
  });

  testWidgets('GattoStateView: Gatto hosts an error with one way forward', (
    t,
  ) async {
    var retried = 0;
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(RegionPalette.rome),
        home: Scaffold(
          body: GattoStateView(
            title: 'I lost the signal',
            message: 'Try again?',
            actionLabel: 'Try again',
            onAction: () => retried++,
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Gatto'), findsOneWidget);
    expect(find.text('I lost the signal'), findsOneWidget);
    await t.tap(find.text('Try again'));
    expect(retried, 1);
  });

  testWidgets('VoiceDots shows four dots and names its state', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: VoiceDots(state: VoiceState.listening)),
      ),
    );
    expect(find.bySemanticsLabel('Gatto is listening'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(VoiceDots),
        matching: find.byType(Opacity),
      ),
      findsNWidgets(4),
    );
  });
}
