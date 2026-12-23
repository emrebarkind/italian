import 'package:material_ui/material_ui.dart';

/// Full-screen, high-contrast view of one phrase to show to someone.
class ShowToLocalCard extends StatelessWidget {
  const ShowToLocalCard({
    super.key,
    required this.italian,
    required this.english,
  });

  final String italian;
  final String english;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const ValueKey('show-to-local'),
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.topRight,
              child: IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close, color: Colors.black),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        italian,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 44,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          color: Colors.black,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        english,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 20,
                          color: Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
