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
import 'scene_list.dart';

/// The Speak tab: Gatto on the stage, always ready to talk, and the scenes
/// that finished lessons open.
class SpeakScreen extends ConsumerStatefulWidget {
  const SpeakScreen({super.key});

  @override
  ConsumerState<SpeakScreen> createState() => _SpeakScreenState();
}

class _SpeakScreenState extends ConsumerState<SpeakScreen> {
  final _scroll = ScrollController();
  final _stage = GlobalKey();

  /// The stage has scrolled out from under the status bar.
  bool _stageGone = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    final stage = _stage.currentContext?.size;
    final gone =
        stage != null &&
        _scroll.offset >
            stage.height -
                GattoRadius.stage -
                MediaQuery.paddingOf(context).top;
    if (gone != _stageGone) setState(() => _stageGone = gone);
  }

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    final name = ref.watch(profileProvider).value?.name.trim() ?? '';
    final scenes = ref.watch(courseScenesProvider);
    final inset = MediaQuery.paddingOf(context);
    final greeting = name.isEmpty
        ? 'Ciao! Shall we talk?'
        : 'Ciao $name! Shall we talk?';

    // No top safe area: the stage runs under the status bar.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        key: const ValueKey('screen-speak'),
        body: Padding(
          // Ends above the tab bar, so nothing opens behind it.
          padding: EdgeInsets.only(bottom: inset.bottom),
          child: LayoutBuilder(
            builder: (context, box) => Stack(
              children: [
                CustomScrollView(
                  controller: _scroll,
                  // No bounce: the stage stays joined to the status bar.
                  physics: const ClampingScrollPhysics(),
                  slivers: scenes.value?.isEmpty ?? false
                      ? [
                          // Nothing below: the stage takes the free space.
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(child: _Stage(greeting)),
                                const _Talk(),
                              ],
                            ),
                          ),
                        ]
                      : [
                          SliverToBoxAdapter(
                            child: _Stage(
                              greeting,
                              key: _stage,
                              minHeight: box.maxHeight * 0.46,
                            ),
                          ),
                          const SliverToBoxAdapter(child: _Talk()),
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(
                              GattoSpace.page,
                              GattoSpace.sm,
                              GattoSpace.page,
                              GattoSpace.xl,
                            ),
                            sliver: SliverToBoxAdapter(
                              child: SceneSection(
                                scenes: scenes,
                                onRetry: () => retryCourseScenes(ref),
                              ),
                            ),
                          ),
                        ],
                ),
                // Keeps the light status bar readable over the list.
                if (_stageGone)
                  Positioned(
                    key: const ValueKey('status-backdrop'),
                    top: 0,
                    left: 0,
                    right: 0,
                    height: inset.top,
                    child: ColoredBox(color: c.stage),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Gatto and the greeting. It grows when the text needs more than
/// [minHeight].
class _Stage extends StatelessWidget {
  const _Stage(this.greeting, {super.key, this.minHeight = 0});

  final String greeting;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    return Stack(
      children: [
        const Positioned.fill(child: GattoStage(mood: GattoMood.talking)),
        // Keeps the title and the status bar readable over Gatto's ears.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: MediaQuery.paddingOf(context).top + 72,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.4, 1],
                colors: [
                  c.stage.withValues(alpha: 0.75),
                  c.stage.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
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
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(left: 6, bottom: 10),
                        child: VoiceDots(state: VoiceState.speaking, size: 8),
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 300),
                        child: GattoBubble.text(greeting, onStage: true),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The screen's one primary action. No lesson, loading or error gates it.
class _Talk extends StatelessWidget {
  const _Talk();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      GattoSpace.page,
      GattoSpace.xl,
      GattoSpace.page,
      GattoSpace.lg,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GattoButton(
          key: const ValueKey('talk-with-gatto'),
          label: 'Talk with Gatto',
          icon: CupertinoIcons.mic,
          maxLines: 2,
          onPressed: () => context.push('/chat'),
        ),
        const SizedBox(height: GattoSpace.sm),
        Text(
          'About things you already know',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: GattoColors.of(context).textMuted),
        ),
      ],
    ),
  );
}
