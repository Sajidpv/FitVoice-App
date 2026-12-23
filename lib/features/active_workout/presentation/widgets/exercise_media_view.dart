import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

/// Center media for the active workout (flows §4): a looping, muted demo clip
/// when one is available, otherwise a calm placeholder. Under reduced-motion
/// the clip isn't looped/played — we show the placeholder instead, so motion
/// is opt-in.
class ExerciseMediaView extends StatefulWidget {
  const ExerciseMediaView({
    super.key,
    this.localPath,
    this.url,
    this.label,
    this.reduceMotion = false,
  });

  final String? localPath;
  final String? url;
  final String? label;
  final bool reduceMotion;

  @override
  State<ExerciseMediaView> createState() => _ExerciseMediaViewState();
}

class _ExerciseMediaViewState extends State<ExerciseMediaView> {
  VideoPlayerController? _controller;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _maybeInit();
  }

  @override
  void didUpdateWidget(covariant ExerciseMediaView old) {
    super.didUpdateWidget(old);
    if (old.localPath != widget.localPath ||
        old.url != widget.url ||
        old.reduceMotion != widget.reduceMotion) {
      _dispose();
      _ready = false;
      _maybeInit();
    }
  }

  Future<void> _maybeInit() async {
    if (widget.reduceMotion) return; // placeholder under reduced motion
    final controller = _build();
    if (controller == null) return; // no source → placeholder
    _controller = controller;
    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(0);
      await controller.play();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      // Decode/availability failure → fall back to the placeholder.
      if (mounted) setState(() => _ready = false);
    }
  }

  VideoPlayerController? _build() {
    if (widget.localPath != null) {
      return VideoPlayerController.file(File(widget.localPath!));
    }
    if (widget.url != null) {
      return VideoPlayerController.networkUrl(Uri.parse(widget.url!));
    }
    return null;
  }

  void _dispose() {
    _controller?.dispose();
    _controller = null;
  }

  @override
  void dispose() {
    _dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (_ready && controller != null && controller.value.isInitialized) {
      return ColoredBox(
        color: Colors.black,
        child: Center(
          child: AspectRatio(
            aspectRatio: controller.value.aspectRatio,
            child: VideoPlayer(controller),
          ),
        ),
      );
    }
    return _Placeholder(label: widget.label);
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({this.label});

  final String? label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: label == null ? 'Exercise demo' : 'Exercise demo: $label',
      image: true,
      child: Container(
        color: scheme.surfaceContainerHighest,
        alignment: Alignment.center,
        child: Icon(
          Icons.fitness_center,
          size: 96,
          color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
        ),
      ),
    );
  }
}
