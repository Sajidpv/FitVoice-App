import 'dart:math';
import 'dart:ui';

import 'motion.dart';

/// Colours the muscles that work, on top of a drawn figure. The first in
/// [muscles] does most of the work and is deep red; the others are paler.
/// Works in the figure's own units with y up.
class MuscleGlow {
  const MuscleGlow(this.muscles, this.view, {this.slim = false});

  final List<String> muscles;
  final MotionView view;

  /// For the simple figure, whose limbs are lines.
  final bool slim;

  static const most = Color(0xFFE3170A);
  static const some = Color(0xFFFFA31A);

  bool get _front => view == MotionView.front;

  /// Chest, back, stomach and hips: under the near arm.
  void trunk(Canvas canvas, Figure f) {
    final up = _unit(f.neck - f.hip);
    final fore = Offset(up.dy, -up.dx);
    final near = slim ? .28 : 1.0;
    Offset at(double high, double out) =>
        f.hip + up * high + fore * out * near;
    // From the front, what lies behind shows at the edges.
    void both(double high, double out, double long, double wide, double k) {
      _oval(canvas, at(high, out), up, long, wide, k);
      _oval(canvas, at(high, -out), up, long, wide, k);
    }

    for (final (m, k) in _strengths) {
      switch (m) {
        case 'chest':
          _front
              ? both(.385, .062, .12, .105, k)
              : _oval(canvas, at(.385, .062), up, .16, .075, k);
        case 'back':
          _front
              ? both(.30, .125, .24, .05, k)
              : _oval(canvas, at(.34, -.055), up, .28, .075, k);
        case 'core':
          _oval(canvas, at(.17, _front ? 0 : .05), up, .21,
              _front ? .13 : .075, k);
        case 'glutes':
          _front
              ? both(.03, .125, .15, .07, k)
              : _oval(canvas, at(-.015, -.065), up, .15, .115, k);
        case 'hips':
          _front
              ? both(.02, .10, .11, .07, k)
              : _oval(canvas, at(-.01, .03), up, .13, .09, k);
        case 'neck':
          _oval(canvas, at(Body.torso + .035, 0), up, .10, .07, k);
      }
    }
  }

  /// Legs, before the near arm crosses them.
  void legs(Canvas canvas, Figure f) {
    for (final leg in _front ? [f.legs.$1, f.legs.$2] : [f.legs.$1]) {
      final thigh = _unit(leg.joint - leg.root);
      final shin = _unit(leg.end - leg.joint);
      final ahead = _front ? Offset.zero : _side(thigh) * (slim ? .4 : 1);
      for (final (m, k) in _strengths) {
        final quads = m == 'quads' || m == 'legs';
        final hams = m == 'hamstrings' || m == 'legs';
        final calves = m == 'calves' || m == 'legs';
        if (quads) {
          _oval(canvas, leg.root + thigh * .22 + ahead * .028, thigh, .27,
              _front ? .095 : .075, k);
        }
        if (hams && !(_front && quads)) {
          _oval(canvas, leg.root + thigh * .24 - ahead * .034, thigh, .25,
              _front ? .06 : .065, k);
        }
        if (calves) {
          _oval(
            canvas,
            leg.joint + shin * .15 - (_front || slim ? Offset.zero : _side(shin)) * .024,
            shin,
            .19,
            _front ? .07 : .06,
            k,
          );
        }
      }
    }
  }

  void arms(Canvas canvas, Figure f) {
    for (final arm in _front ? [f.arms.$1, f.arms.$2] : [f.arms.$1]) {
      final upper = _unit(arm.joint - arm.root);
      final ahead = _front || slim ? Offset.zero : _side(upper);
      for (final (m, k) in _strengths) {
        switch (m) {
          case 'shoulders':
            _oval(canvas, arm.root + upper * .035, upper, .13, .095, k);
          case 'biceps':
            _oval(canvas, arm.root + upper * .17 + ahead * .016, upper, .17,
                .052, k);
          case 'triceps':
            _oval(canvas, arm.root + upper * .17 - ahead * .016, upper, .18,
                .052, k);
        }
      }
    }
  }

  /// 1 for the main muscle, less for those that help.
  Iterable<(String, double)> get _strengths sync* {
    for (var i = muscles.length - 1; i >= 0; i--) {
      yield (muscles[i], i == 0 ? 1 : i == 1 ? .62 : .42);
    }
  }

  static Offset _unit(Offset o) => o.distance < 1e-6 ? const Offset(0, 1) : o / o.distance;

  /// Forward for a limb that hangs down.
  static Offset _side(Offset way) => Offset(-way.dy, way.dx);

  void _oval(
    Canvas canvas,
    Offset centre,
    Offset along,
    double long,
    double wide,
    double strength,
  ) {
    final broad = slim ? min(wide * 1.1, .095) : wide * 1.2;
    final main = strength == 1;
    final colour = main ? most : some;
    canvas
      ..save()
      ..translate(centre.dx, centre.dy)
      ..rotate(atan2(along.dy, along.dx))
      ..scale(long * .55, broad / 2)
      ..drawCircle(
        Offset.zero,
        1,
        Paint()
          ..shader = Gradient.radial(
            Offset.zero,
            1,
            [
              colour.withValues(alpha: main ? .97 : .95),
              colour.withValues(alpha: main ? .90 : .35 + strength * .6),
              colour.withValues(alpha: 0),
            ],
            [0, .68, 1],
          ),
      )
      ..restore();
  }
}
