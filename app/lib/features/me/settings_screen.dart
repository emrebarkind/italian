import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../data/purchases.dart';
import '../reminders/reminder_scheduler.dart';

/// Settings: the daily reminder time.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _changeTime(
    BuildContext context,
    WidgetRef ref,
    String current,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final picked = await ref.read(timePickerProvider)(
      context,
      parseReminderTime(current),
    );
    if (picked == null) return;
    final repo = ref.read(userRepositoryProvider);
    final scheduler = ref.read(reminderSchedulerProvider);
    final profile = await repo.watchProfile().first;
    if (profile == null) return;
    final result = await applyReminder(scheduler, formatReminderTime(picked));
    if (!result.granted) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Turn on notifications in Settings so Gatto can remind you.',
          ),
        ),
      );
    }
    // Not awaited: Firestore completes writes on server acknowledgement.
    repo.saveProfile(
      profile.copyWith(
        reminderTime: formatReminderTime(picked),
        timezone: result.timezone ?? profile.timezone,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).value;
    return Scaffold(
      key: const ValueKey('screen-settings'),
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          ListTile(
            title: const Text('Restore purchases'),
            leading: const Icon(Icons.restore),
            onTap: () async {
              String message;
              try {
                final restored = await ref.read(purchasesProvider).restore();
                message = restored
                    ? 'Purchases restored.'
                    : 'No active purchases found.';
              } catch (_) {
                message = 'Could not restore purchases. Try again.';
              }
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(message)));
              }
            },
          ),
          ListTile(
            key: const ValueKey('reminder-time'),
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('Daily reminder'),
            subtitle: const Text('Gatto nudges you at this time.'),
            trailing: Text(
              profile?.reminderTime ?? '',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            onTap: profile == null
                ? null
                : () => _changeTime(context, ref, profile.reminderTime),
          ),
        ],
      ),
    );
  }
}
