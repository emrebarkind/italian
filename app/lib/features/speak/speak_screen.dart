import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../app/providers.dart';
import '../../ui/gatto_bubble.dart';
import '../../ui/gatto_button.dart';
import '../../ui/gatto_stage.dart';
import '../../ui/voice_dots.dart';
import '../gatto/gatto_mood.dart';

/// The Speak tab: Gatto on the stage and one way to start talking.
class SpeakScreen extends ConsumerWidget {
  const SpeakScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = GattoColors.of(context);
    final name = ref.watch(profileProvider).value?.name;
    final bottom = MediaQuery.paddingOf(context).bottom;
    // No top safe area: the stage runs under the status bar.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        key: const ValueKey('screen-speak'),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: GattoStage(
                mood: GattoMood.talking,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      GattoSpace.page,
                      GattoSpace.md,
                      GattoSpace.page,
                      GattoSpace.page,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Speak',
                          style: TextStyle(
                            fontFamily: gattoDisplayFont,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: c.onStage,
                          ),
                        ),
                        const Spacer(),
                        const Padding(
                          padding: EdgeInsets.only(left: 6, bottom: 10),
                          child: VoiceDots(state: VoiceState.speaking, size: 8),
                        ),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 300),
                          child: GattoBubble.text(
                            name == null
                                ? 'Ciao! Shall we talk?'
                                : 'Ciao $name! Shall we talk?',
                            onStage: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                GattoSpace.page,
                GattoSpace.xl,
                GattoSpace.page,
                GattoSpace.lg + bottom,
              ),
              child: GattoButton(
                key: const ValueKey('talk-with-gatto'),
                label: 'Talk with Gatto',
                icon: CupertinoIcons.mic,
                onPressed: () => context.push('/chat'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
