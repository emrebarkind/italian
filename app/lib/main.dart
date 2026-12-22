import 'package:flutter/widgets.dart';

import 'app/bootstrap.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ViaggioRoot(start: () => bootstrap(const FirebaseBootstrapServices())),
  );
}
