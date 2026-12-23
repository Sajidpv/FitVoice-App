import 'dart:async';

import 'package:camera/camera.dart';
import 'package:injectable/injectable.dart';

typedef PulseSample = ({Duration at, double brightness, bool finger});

/// Watches a fingertip over the back camera with its light on.
abstract class PulseCamera {
  /// Fails if there is no camera or it is not allowed. Cancelling the
  /// subscription turns the light off.
  Stream<PulseSample> watch();
}

@LazySingleton(as: PulseCamera)
class PhonePulseCamera implements PulseCamera {
  @override
  Stream<PulseSample> watch() {
    late final StreamController<PulseSample> out;
    CameraController? camera;
    var cancelled = false;

    Future<void> close() async {
      final c = camera;
      camera = null;
      if (c == null) return;
      try {
        if (c.value.isStreamingImages) await c.stopImageStream();
        await c.setFlashMode(FlashMode.off);
      } catch (_) {}
      await c.dispose();
    }

    Future<void> open() async {
      try {
        final back = (await availableCameras()).firstWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
        );
        final c = CameraController(
          back,
          ResolutionPreset.low,
          enableAudio: false,
          imageFormatGroup: ImageFormatGroup.yuv420,
        );
        camera = c;
        await c.initialize();
        if (cancelled) return await close();
        await c.setFlashMode(FlashMode.torch);
        final clock = Stopwatch()..start();
        await c.startImageStream((image) {
          if (cancelled || image.planes.length < 2) return;
          final y = _mean(image.planes[0]);
          // Light through a finger is almost only red, so the red-difference
          // plane is high and the blue one low. iOS puts both in one plane.
          final double red, blue;
          if (image.planes.length > 2) {
            blue = _mean(image.planes[1]);
            red = _mean(image.planes[2]);
          } else {
            blue = _mean(image.planes[1], step: 2);
            red = _mean(image.planes[1], step: 2, from: 1);
          }
          out.add(
            (
              at: clock.elapsed,
              brightness: y,
              finger: red > 145 && red - blue > 30,
            ),
          );
        });
        // Left alone, the camera would even out the very changes we want.
        await Future<void>.delayed(const Duration(milliseconds: 800));
        if (!cancelled) await c.setExposureMode(ExposureMode.locked);
      } catch (error, stack) {
        await close();
        if (!cancelled) out.addError(error, stack);
      }
    }

    out = StreamController<PulseSample>(
      onListen: open,
      onCancel: () async {
        cancelled = true;
        await close();
      },
    );
    return out.stream;
  }

  /// Average of the plane, reading a scattering of its pixels.
  static double _mean(Plane plane, {int? step, int from = 0}) {
    final bytes = plane.bytes;
    final pixel = step ?? plane.bytesPerPixel ?? 1;
    final stride = pixel * 7;
    var sum = 0, count = 0;
    for (var i = from; i < bytes.length; i += stride) {
      sum += bytes[i];
      count++;
    }
    return count == 0 ? 0 : sum / count;
  }
}
