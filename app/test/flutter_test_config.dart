import 'dart:async';

import 'package:viaggio/app/gatto_colors.dart';

/// Runs before every test file. Looping motion (breathing, voice dots) is
/// off so `pumpAndSettle` can finish.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  GattoMotion.loops = false;
  await testMain();
}
