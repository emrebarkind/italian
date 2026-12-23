import 'dart:convert';

import 'package:flutter/services.dart';

import '../domain/italy_now/phrasebook.dart';

const phrasebookAsset = 'assets/italy_now/phrasebook.json';

/// Reads the bundled, editor-curated phrasebook. Offline: no network.
class PhrasebookRepository {
  PhrasebookRepository([AssetBundle? bundle]) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;

  Future<Phrasebook> load() async => Phrasebook.fromJson(
    jsonDecode(await _bundle.loadString(phrasebookAsset))
        as Map<String, dynamic>,
  );
}
