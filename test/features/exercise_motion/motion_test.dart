import 'dart:io';
import 'dart:ui' as ui;

import 'package:fitvoice/core/catalog/exercise_traits.dart';
import 'package:fitvoice/core/settings/workout_preferences.dart';
import 'package:fitvoice/features/exercise_motion/motion.dart';
import 'package:fitvoice/features/exercise_motion/motion_view.dart';
import 'package:fitvoice/features/exercise_motion/motions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every exercise has an animation', () {
    expect(exerciseMotions.keys.toSet(), exerciseTraits.keys.toSet());
  });

  test('bones keep their length and nothing goes through the floor', () {
    for (final MapEntry(:key, :value) in exerciseMotions.entries) {
      // Its knees point at the viewer, so they look shorter.
      if (value.poses.any((p) => p.bend != (1.0, 1.0))) continue;
      for (var i = 0; i < 40; i++) {
        final f = value.at(i / 40);
        for (final (limb, a, b) in [
          (f.legs.$1, Body.thigh, Body.shin),
          (f.legs.$2, Body.thigh, Body.shin),
          (f.arms.$1, Body.upperArm, Body.forearm),
          (f.arms.$2, Body.upperArm, Body.forearm),
        ]) {
          expect((limb.joint - limb.root).distance, closeTo(a, .01),
              reason: key);
          expect((limb.end - limb.joint).distance, closeTo(b, .01),
              reason: key);
          expect(limb.end.dy, greaterThan(-.08), reason: '$key end');
          expect(limb.joint.dy, greaterThan(-.08), reason: '$key joint');
        }
      }
    }
  });

  // Not a check: a sheet to look at. Run with MOTION_SHEET=path.
  final sheet = Platform.environment['MOTION_SHEET'];
  testWidgets('sheet', skip: sheet == null, (tester) async {
    const cell = Size(240, 200);
    const across = 4;
    final all = exerciseMotions.entries.toList();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..drawColor(Colors.white, BlendMode.src);
    const columns = 3;
    for (final (i, e) in all.indexed) {
      final col = i % columns, row = i ~/ columns;
      for (var k = 0; k < across; k++) {
        canvas
          ..save()
          ..translate((col * across + k) * cell.width, row * cell.height);
        MotionPainter(e.value, Colors.black, AlwaysStoppedAnimation(k / across),
                style: i % 3 == 0 ? FigureStyle.lines : FigureStyle.human,
                woman: i.isOdd,
                muscles: exerciseTraits[e.key]!.muscles)
            .paint(canvas, cell);
        canvas.restore();
      }
      canvas.drawRect(
        Rect.fromLTWH(col * across * cell.width, row * cell.height,
            across * cell.width, cell.height),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = Colors.blue,
      );
    }
    final rows = (all.length / columns).ceil();
    await tester.runAsync(() async {
      final image = await recorder.endRecording().toImage(
            (columns * across * cell.width).toInt(),
            (rows * cell.height).toInt(),
          );
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File(sheet!).writeAsBytesSync(png!.buffer.asUint8List());
    });
  });
}
