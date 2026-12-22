import 'package:material_ui/material_ui.dart';

/// Temporary screen behind a route; later tasks replace it.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({super.key, required this.title, this.keyName});

  final String title;
  final String? keyName;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: ValueKey('screen-${keyName ?? title.toLowerCase()}'),
      body: Center(
        child: Text(title, style: Theme.of(context).textTheme.headlineMedium),
      ),
    );
  }
}
