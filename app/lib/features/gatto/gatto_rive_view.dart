import 'package:material_ui/material_ui.dart';
import 'package:rive/rive.dart' as rive;

import 'gatto_mood.dart';

/// Builds the Rive-backed avatar. [onFailed] must be called if the Rive file
/// cannot be loaded or lacks the expected state machine, so the caller can fall
/// back to a static image. This is the only file that touches the Rive runtime.
typedef GattoRiveViewBuilder = Widget Function(
  BuildContext context,
  GattoMood mood,
  VoidCallback onFailed,
);

const gattoRiveAsset = 'assets/rive/gatto.riv';
const gattoStateMachine = 'gatto';

Widget defaultGattoRiveViewBuilder(
  BuildContext context,
  GattoMood mood,
  VoidCallback onFailed,
) => GattoRiveView(mood: mood, onFailed: onFailed);

/// Plays `assets/rive/gatto.riv`, state machine `gatto`: number input `mood`
/// (the [GattoMood] index) and boolean input `talking`.
class GattoRiveView extends StatefulWidget {
  const GattoRiveView({super.key, required this.mood, required this.onFailed});

  final GattoMood mood;
  final VoidCallback onFailed;

  @override
  State<GattoRiveView> createState() => _GattoRiveViewState();
}

class _GattoRiveViewState extends State<GattoRiveView> {
  rive.FileLoader? _loader;
  rive.NumberInput? _mood;
  rive.BooleanInput? _talking;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  /// Initialised once per app, not per mount.
  static Future<bool>? _nativeInit;

  Future<void> _init() async {
    try {
      final ok = await (_nativeInit ??= rive.RiveNative.init());
      if (!ok) {
        _nativeInit = null; // allow a later retry
        _fail();
        return;
      }
      if (!mounted) return;
      setState(() {
        _loader = rive.FileLoader.fromAsset(
          gattoRiveAsset,
          riveFactory: rive.Factory.rive,
        );
      });
    } catch (_) {
      _fail();
    }
  }

  void _fail() {
    if (_failed) return;
    _failed = true;
    // Defer: may be called during build/layout.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onFailed();
    });
  }

  void _apply() {
    _mood?.value = widget.mood.index.toDouble();
    _talking?.value = widget.mood == GattoMood.talking;
  }

  @override
  void didUpdateWidget(GattoRiveView old) {
    super.didUpdateWidget(old);
    if (old.mood != widget.mood) _apply();
  }

  @override
  void dispose() {
    _loader?.dispose();
    _loader = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loader = _loader;
    if (loader == null) return const SizedBox.shrink();
    return rive.RiveWidgetBuilder(
      fileLoader: loader,
      stateMachineSelector: rive.StateMachineSelector.byName(
        gattoStateMachine,
      ),
      onLoaded: (state) {
        final sm = state.controller.stateMachine;
        // Inputs are mandated by the Gatto asset contract.
        // ignore: deprecated_member_use
        _mood = sm.number('mood');
        // ignore: deprecated_member_use
        _talking = sm.boolean('talking');
        if (_mood == null && _talking == null) {
          _fail();
          return;
        }
        _apply();
      },
      onFailed: (_, _) => _fail(),
      builder: (context, state) => switch (state) {
        rive.RiveLoaded() => rive.RiveWidget(
          controller: state.controller,
          fit: rive.Fit.contain,
        ),
        _ => const SizedBox.shrink(),
      },
    );
  }
}
