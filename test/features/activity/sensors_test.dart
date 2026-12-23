import 'dart:math';

import 'package:fitvoice/features/active_workout/domain/services/rep_counter.dart';
import 'package:fitvoice/features/activity/domain/pulse_estimator.dart';
import 'package:fitvoice/features/activity/domain/route.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('route', () {
    final start = DateTime(2026, 12, 23, 7);
    const perMetre = 1 / 111195.0; // degrees of latitude

    test('measures distance and pace, ignoring wobble and jumps', () {
      final random = Random(1);
      final route = WalkRoute();
      // 1.2 km at 1.5 m/s, read every 2 s with about 2 m of error.
      for (var s = 0; s <= 800; s += 2) {
        double off() => (random.nextDouble() - .5) * 4 * perMetre;
        route.add(10 + s * 1.5 * perMetre + off(), 76 + off(),
            start.add(Duration(seconds: s)),
            accuracy: 8);
        if (s == 300) {
          // A reflection off a building, 400 m away.
          expect(
            route.add(10.05, 76, start.add(const Duration(seconds: 301)),
                accuracy: 10),
            isFalse,
          );
        }
      }
      expect(route.metres, closeTo(1200, 70));
      expect(route.kilometres, hasLength(1));
      expect(route.kilometres.single.inSeconds, closeTo(667, 40));
      expect(WalkRoute.pace(1200, const Duration(seconds: 800)), '11:07');
    });

    test('standing still goes nowhere', () {
      final random = Random(2);
      final route = WalkRoute();
      for (var s = 0; s < 600; s++) {
        double off() => (random.nextDouble() - .5) * 6 * perMetre;
        route.add(10 + off(), 76 + off(), start.add(Duration(seconds: s)),
            accuracy: 12);
      }
      expect(route.metres, lessThan(40));
    });

    test('a pause breaks the line, and storage keeps it broken', () {
      final route = WalkRoute()
        ..add(10, 76, start, accuracy: 5)
        ..add(10 + 100 * perMetre, 76, start.add(const Duration(seconds: 50)),
            accuracy: 5)
        ..lift()
        ..add(10.01, 76, start.add(const Duration(minutes: 9)), accuracy: 5);
      expect(route.metres, closeTo(100, 1));
      expect(WalkRoute.decode(route.encode())!.metres, closeTo(100, 1.5));
      expect(WalkRoute.decode('nonsense'), isNull);
      expect(route.add(10.02, 76, start.add(const Duration(hours: 1)),
          accuracy: 80), isFalse);
    });
  });

  group('pulse', () {
    int? measure(double bpm, {double noise = .3, double beat = 1}) {
      final random = Random(3);
      final e = PulseEstimator();
      var t = 0.0;
      while (t < 20) {
        final phase = 2 * pi * bpm / 60 * t;
        // A pulse wave has a smaller second bump, and pressure drifts.
        final v = 120 +
            beat * (sin(phase) + .4 * sin(2 * phase + 1)) +
            6 * sin(t / 4) +
            (random.nextDouble() - .5) * 2 * noise;
        e.add(Duration(microseconds: (t * 1e6).round()), v);
        t += 1 / 30 + (random.nextDouble() - .5) * .01;
      }
      return e.estimate();
    }

    test('is right across the range', () {
      for (final bpm in [48, 62, 75, 90, 110, 140, 170]) {
        expect(measure(bpm.toDouble()), closeTo(bpm, 3), reason: '$bpm');
      }
    });

    test('says nothing without a clear beat', () {
      expect(measure(75, beat: 0, noise: 1), isNull);
      expect(measure(75, beat: .15, noise: 2), isNull);
      expect(PulseEstimator().estimate(), isNull);
    });
  });

  group('reps', () {
    /// Reps of [depth] metres taking [every] seconds, phone at an odd angle.
    int count({
      required int reps,
      double every = 3,
      double depth = .4,
      double noise = .4,
      double pause = .5,
    }) {
      final random = Random(4);
      final counter = RepCounter();
      const dt = .02;
      const angle = .6;
      final cycle = every + pause;
      for (var t = 0.0; t < 2 + reps * cycle + 2; t += dt) {
        final into = t - 2;
        var up = 0.0;
        if (into >= 0 && into < reps * cycle && into % cycle < every) {
          // Down and up again: height = -depth/2 * (1 - cos).
          final w = 2 * pi / every;
          up = -depth / 2 * w * w * cos(w * (into % cycle));
        }
        double n() => (random.nextDouble() - .5) * 2 * noise;
        final a = 9.81 + up;
        counter.add(
          Duration(microseconds: (t * 1e6).round()),
          a * sin(angle) + n(),
          a * cos(angle) + n(),
          n(),
        );
      }
      return counter.count;
    }

    test('counts slow, normal and quick reps', () {
      expect(count(reps: 10), 10);
      expect(count(reps: 12, every: 2, pause: .2), 12);
      expect(count(reps: 8, every: 4), 8);
      expect(count(reps: 20, every: 1.2, pause: 0), closeTo(20, 1));
    });

    test('does not count standing or fidgeting', () {
      expect(count(reps: 0), 0);
      expect(count(reps: 10, depth: .03), 0);
    });
  });
}
