import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/features/gatto/gatto_avatar.dart';
import 'package:viaggio/features/gatto/gatto_placeholder.dart';
import 'package:viaggio/features/gatto/gatto_rive_view.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/iZk9HQAAAABJRU5ErkJggg==',
);

class _FakeBundle extends CachingAssetBundle {
  _FakeBundle(this.files);
  final Map<String, Uint8List> files;
  @override
  Future<ByteData> load(String key) async {
    final f = files[key];
    if (f == null) throw FlutterError('Unable to load asset: $key');
    return ByteData.sublistView(f);
  }
}

Widget _wrap(Widget w) => MaterialApp(
  home: Scaffold(body: Center(child: w)),
);

String? _imageName(WidgetTester t) {
  final img = t.widgetList<Image>(find.byType(Image)).firstOrNull;
  return (img?.image as AssetImage?)?.assetName;
}

void main() {
  const riveAsset = 'assets/rive/gatto.riv';
  String png(GattoMood m) => 'assets/gatto/states/${m.name}.png';

  test('asset paths use the gatto names', () {
    expect(gattoStateImage(GattoMood.happy), 'assets/gatto/states/happy.png');
    expect(gattoRiveAsset, riveAsset);
    expect(gattoStateMachine, 'gatto');
  });

  testWidgets('avatar and placeholder are labelled Gatto', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _wrap(
        GattoAvatar(mood: GattoMood.idle, assets: GattoAssets(_FakeBundle({}))),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Gatto'), findsOneWidget);
    await tester.pumpWidget(_wrap(const GattoPlaceholder()));
    expect(find.bySemanticsLabel('Gatto'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('placeholder is a yellow cat in ink, whatever the theme', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(colorSchemeSeed: const Color(0xFF2F4858)),
        home: const Scaffold(body: Center(child: GattoPlaceholder(size: 80))),
      ),
    );
    final painter =
        tester
                .widget<CustomPaint>(
                  find.descendant(
                    of: find.byType(GattoPlaceholder),
                    matching: find.byType(CustomPaint),
                  ),
                )
                .painter!
            as GattoFacePainter;
    expect(painter.fur, AppColors.gattoYellow);
    expect(painter.ink, AppColors.onGattoYellow);
    expect(tester.getSize(find.byType(GattoPlaceholder)), const Size(80, 80));
  });

  testWidgets('missing .riv falls back to the static image for the mood', (
    tester,
  ) async {
    final assets = GattoAssets(
      _FakeBundle({for (final m in GattoMood.values) png(m): _png}),
    );
    await tester.pumpWidget(
      _wrap(
        GattoAvatar(
          mood: GattoMood.happy,
          assets: assets,
          riveViewBuilder: (_, _, _) => fail('rive must not be built'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_imageName(tester), png(GattoMood.happy));

    await tester.pumpWidget(
      _wrap(
        GattoAvatar(
          mood: GattoMood.thinking,
          assets: assets,
          riveViewBuilder: (_, _, _) => fail('rive must not be built'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_imageName(tester), png(GattoMood.thinking));
  });

  testWidgets('missing .riv and image falls back to the placeholder', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        GattoAvatar(
          mood: GattoMood.idle,
          size: 40,
          assets: GattoAssets(_FakeBundle({})),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GattoPlaceholder), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('undecodable image falls back to the placeholder', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        GattoAvatar(
          mood: GattoMood.idle,
          assets: GattoAssets(
            _FakeBundle({
              png(GattoMood.idle): Uint8List.fromList([1, 2, 3]),
            }),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GattoPlaceholder), findsOneWidget);
  });

  testWidgets('rive view receives the mood and updates on change', (
    tester,
  ) async {
    final assets = GattoAssets(_FakeBundle({riveAsset: Uint8List(4)}));
    final seen = <GattoMood>[];
    Widget avatar(GattoMood m) => _wrap(
      GattoAvatar(
        mood: m,
        assets: assets,
        riveViewBuilder: (_, mood, _) {
          seen.add(mood);
          return Text('rive:${mood.index}:${mood == GattoMood.talking}');
        },
      ),
    );
    await tester.pumpWidget(avatar(GattoMood.idle));
    await tester.pumpAndSettle();
    expect(find.text('rive:0:false'), findsOneWidget);
    await tester.pumpWidget(avatar(GattoMood.talking));
    await tester.pumpAndSettle();
    expect(find.text('rive:2:true'), findsOneWidget);
    expect(seen, containsAllInOrder([GattoMood.idle, GattoMood.talking]));
  });

  testWidgets('rive load failure falls back to static image, no throw', (
    tester,
  ) async {
    final assets = GattoAssets(
      _FakeBundle({riveAsset: Uint8List(4), png(GattoMood.listening): _png}),
    );
    await tester.pumpWidget(
      _wrap(
        GattoAvatar(
          mood: GattoMood.listening,
          assets: assets,
          riveViewBuilder: (_, _, onFailed) {
            WidgetsBinding.instance.addPostFrameCallback((_) => onFailed());
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_imageName(tester), png(GattoMood.listening));
    expect(tester.takeException(), isNull);
  });

  testWidgets('animate: false never builds the rive view', (tester) async {
    final assets = GattoAssets(
      _FakeBundle({riveAsset: Uint8List(4), png(GattoMood.idle): _png}),
    );
    await tester.pumpWidget(
      _wrap(
        GattoAvatar(
          mood: GattoMood.idle,
          animate: false,
          assets: assets,
          riveViewBuilder: (_, _, _) => fail('rive must not be built'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_imageName(tester), png(GattoMood.idle));
  });

  testWidgets('the code-drawn Gatto changes face with the mood', (
    tester,
  ) async {
    GattoFacePainter painter() =>
        tester
                .widget<CustomPaint>(
                  find.descendant(
                    of: find.byType(GattoPlaceholder),
                    matching: find.byType(CustomPaint),
                  ),
                )
                .painter!
            as GattoFacePainter;
    await tester.pumpWidget(
      const MaterialApp(home: GattoPlaceholder(mood: GattoMood.happy)),
    );
    final happy = painter();
    expect(happy.mood, GattoMood.happy);
    await tester.pumpWidget(
      const MaterialApp(home: GattoPlaceholder(mood: GattoMood.talking)),
    );
    expect(painter().shouldRepaint(happy), isTrue);
  });
}
