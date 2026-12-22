import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/features/giulia/giulia_avatar.dart';
import 'package:viaggio/features/giulia/giulia_placeholder.dart';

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
  const riveAsset = 'assets/rive/giulia.riv';
  String png(GiuliaMood m) => 'assets/giulia/states/${m.name}.png';

  testWidgets('missing .riv falls back to the static image for the mood', (
    tester,
  ) async {
    final assets = GiuliaAssets(
      _FakeBundle({for (final m in GiuliaMood.values) png(m): _png}),
    );
    await tester.pumpWidget(
      _wrap(
        GiuliaAvatar(
          mood: GiuliaMood.happy,
          assets: assets,
          riveViewBuilder: (_, _, _) => fail('rive must not be built'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_imageName(tester), png(GiuliaMood.happy));

    await tester.pumpWidget(
      _wrap(
        GiuliaAvatar(
          mood: GiuliaMood.thinking,
          assets: assets,
          riveViewBuilder: (_, _, _) => fail('rive must not be built'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_imageName(tester), png(GiuliaMood.thinking));
  });

  testWidgets('missing .riv and image falls back to the placeholder', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        GiuliaAvatar(
          mood: GiuliaMood.idle,
          size: 40,
          assets: GiuliaAssets(_FakeBundle({})),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GiuliaPlaceholder), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('undecodable image falls back to the placeholder', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        GiuliaAvatar(
          mood: GiuliaMood.idle,
          assets: GiuliaAssets(
            _FakeBundle({
              png(GiuliaMood.idle): Uint8List.fromList([1, 2, 3]),
            }),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GiuliaPlaceholder), findsOneWidget);
  });

  testWidgets('rive view receives the mood and updates on change', (
    tester,
  ) async {
    final assets = GiuliaAssets(_FakeBundle({riveAsset: Uint8List(4)}));
    final seen = <GiuliaMood>[];
    Widget avatar(GiuliaMood m) => _wrap(
      GiuliaAvatar(
        mood: m,
        assets: assets,
        riveViewBuilder: (_, mood, _) {
          seen.add(mood);
          return Text('rive:${mood.index}:${mood == GiuliaMood.talking}');
        },
      ),
    );
    await tester.pumpWidget(avatar(GiuliaMood.idle));
    await tester.pumpAndSettle();
    expect(find.text('rive:0:false'), findsOneWidget);
    await tester.pumpWidget(avatar(GiuliaMood.talking));
    await tester.pumpAndSettle();
    expect(find.text('rive:2:true'), findsOneWidget);
    expect(seen, containsAllInOrder([GiuliaMood.idle, GiuliaMood.talking]));
  });

  testWidgets('rive load failure falls back to static image, no throw', (
    tester,
  ) async {
    final assets = GiuliaAssets(
      _FakeBundle({riveAsset: Uint8List(4), png(GiuliaMood.listening): _png}),
    );
    await tester.pumpWidget(
      _wrap(
        GiuliaAvatar(
          mood: GiuliaMood.listening,
          assets: assets,
          riveViewBuilder: (_, _, onFailed) {
            WidgetsBinding.instance.addPostFrameCallback((_) => onFailed());
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_imageName(tester), png(GiuliaMood.listening));
    expect(tester.takeException(), isNull);
  });

  testWidgets('animate: false never builds the rive view', (tester) async {
    final assets = GiuliaAssets(
      _FakeBundle({riveAsset: Uint8List(4), png(GiuliaMood.idle): _png}),
    );
    await tester.pumpWidget(
      _wrap(
        GiuliaAvatar(
          mood: GiuliaMood.idle,
          animate: false,
          assets: assets,
          riveViewBuilder: (_, _, _) => fail('rive must not be built'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(_imageName(tester), png(GiuliaMood.idle));
  });
}
