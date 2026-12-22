import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';

/// Shown while it is not yet known whether a profile exists. A load error is
/// not "no profile": it offers Try again instead of restarting onboarding.
class StartScreen extends ConsumerWidget {
  const StartScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(hasProfileProvider);
    return Scaffold(
      key: const ValueKey('screen-start'),
      body: Center(
        child: profile.hasError && !profile.isLoading
            ? Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      "We couldn't load your profile. Check your connection.",
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      key: const ValueKey('start-retry'),
                      onPressed: () {
                        ref.invalidate(hasProfileProvider);
                        ref.invalidate(profileProvider);
                      },
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              )
            : const CircularProgressIndicator(),
      ),
    );
  }
}
