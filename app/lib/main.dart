import 'package:flutter/widgets.dart';

import 'app/bootstrap.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    GattoRoot(start: () => bootstrap(const FirebaseBootstrapServices())),
  );
}
