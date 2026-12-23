import 'dart:math';
import 'dart:ui';

/// A drawn person that shows how an exercise goes. Pure geometry: a pose says
/// where the hips, hands and feet are, and the knees and elbows follow from
/// fixed bone lengths, so planted feet stay planted.
///
/// Units are metres-ish, the floor is y = 0 and up is positive.
abstract final class Body {
  static const thigh = .43, shin = .43, torso = .50;
  static const upperArm = .29, forearm = .27, neck = .10, head = .105;
  static const shoulders = .17, hips = .09; // half widths, seen from the front
}

/// Seen from the side the person faces right.
enum MotionView { side, front }

enum Prop {
  chair,
  wall,
  table,
  dumbbells,
  oneDumbbell,
  hipDumbbell,

  /// In the hands, or across the upper back.
  barbell,
  backBarbell,
  kettlebell,

  /// From the hands to [Motion.anchor], or from hand to hand without one.
  band,

  /// The loop around the knees.
  kneeBand,

  /// Thin, from the hands to [Motion.anchor].
  cable,

  /// A bar to hang from, where the hands are.
  highBar,

  /// Padded seat with a tall back, at [Motion.propX].
  seat,

  /// A flat pad under somebody lying down.
  bench,

  /// A plate the feet press, and a sloping seat.
  legPress,

  /// The round pad in front of or behind the ankles.
  ankleRoller,
  treadmill,
  bike,
  rower,
}

/// Limbs are given left then right; from the side, left is the near one.
class Pose {
  const Pose(
    this.hip,
    this.lean,
    this.hands,
    this.feet, {
    this.planted = false,
    this.look = 0,
    this.bend = (1, 1),
    this.arch = 0,
  });

  final Offset hip;

  /// Degrees the back tips forward; 90 is face down, -90 is on the back.
  final double lean;

  /// Measured from the shoulders, or from the floor when [planted].
  final (Offset, Offset) hands;
  final (Offset, Offset) feet;
  final bool planted;

  /// Extra degrees the head tips forward.
  final double look;

  /// How much of each knee's bend is seen; less when it points at us.
  final (double, double) bend;

  /// How far the back rounds (above 0) or hollows, seen from the side.
  final double arch;

  Pose get swapped => Pose(
        hip,
        lean,
        (hands.$2, hands.$1),
        (feet.$2, feet.$1),
        planted: planted,
        look: look,
        bend: (bend.$2, bend.$1),
        arch: arch,
      );

  /// The same pose facing the other way, for front views.
  Pose get mirrored {
    Offset flip(Offset o) => Offset(-o.dx, o.dy);
    return Pose(
      flip(hip),
      -lean,
      (flip(hands.$2), flip(hands.$1)),
      (flip(feet.$2), flip(feet.$1)),
      planted: planted,
      look: -look,
      bend: (bend.$2, bend.$1),
    );
  }
}

class Limb {
  const Limb(this.root, this.joint, this.end);
  final Offset root;
  final Offset joint;
  final Offset end;
}

/// A pose worked out to every joint.
class Figure {
  const Figure({
    required this.hip,
    required this.neck,
    required this.head,
    required this.arms,
    required this.legs,
    this.arch = 0,
  });

  final Offset hip;
  final Offset neck;
  final Offset head;
  final (Limb, Limb) arms;
  final (Limb, Limb) legs;
  final double arch;

  Iterable<Offset> get points sync* {
    yield hip;
    yield neck;
    yield head + const Offset(0, Body.head);
    yield head - const Offset(0, Body.head);
    for (final l in [arms.$1, arms.$2, legs.$1, legs.$2]) {
      yield l.joint;
      yield l.end;
    }
  }
}

class Motion {
  const Motion(
    this.view,
    this.poses, {
    this.seconds = 3,
    this.otherSide = false,
    this.props = const {},
    this.propX = 0,
    this.knees = 1,
    this.elbows = -1,
    this.squeeze = false,
    this.anchor,
  });

  final MotionView view;

  /// Shown one after another, then back to the first.
  final List<Pose> poses;
  final double seconds;

  /// Do it all again with left and right exchanged.
  final bool otherSide;
  final Set<Prop> props;
  final double propX;

  /// Which way the joints fold, seen from the side: 1 is forward.
  final double knees;
  final double elbows;

  /// Shows the pelvic floor tightening in the first half of each round,
  /// because nothing else about it can be seen.
  final bool squeeze;

  /// Where a band or cable is fixed.
  final Offset? anchor;

  List<Pose> get _all => [
        ...poses,
        if (otherSide)
          for (final p in poses)
            view == MotionView.front ? p.mirrored : p.swapped,
      ];

  /// [t] counts whole cycles.
  Figure at(double t) {
    final all = _all;
    final place = (t % 1) * all.length;
    final i = place.floor() % all.length;
    // Ease in and out, and rest a moment in each pose.
    final x = ((place - place.floor()) * 1.25).clamp(0.0, 1.0);
    final eased = x * x * (3 - 2 * x);
    return _between(all[i], all[(i + 1) % all.length], eased);
  }

  Figure _between(Pose a, Pose b, double x) {
    final from = _root(a), to = _root(b);
    Offset mix(Offset p, Offset q) => Offset.lerp(p, q, x)!;
    final hip = mix(a.hip, b.hip);
    final lean = lerpDouble(a.lean, b.lean, x)!;
    final look = lerpDouble(a.look, b.look, x)!;
    final (neck, shoulders, hips) = _trunk(hip, lean);
    final front = view == MotionView.front;
    Limb leg(Offset root, Offset foot, double side, double bend) =>
        _limb(root, foot, Body.thigh, Body.shin, (front ? side : knees) * bend);
    Limb arm(Offset root, Offset hand, double side) {
      if (!front) {
        return _limb(root, hand, Body.upperArm, Body.forearm, elbows);
      }
      // From the front, elbows point away from the body.
      final a = _limb(root, hand, Body.upperArm, Body.forearm, 1);
      final b = _limb(root, hand, Body.upperArm, Body.forearm, -1);
      return a.joint.dx * side >= b.joint.dx * side ? a : b;
    }

    final tip = (lean + look) * pi / 180;
    return Figure(
      hip: hip,
      neck: neck,
      arch: lerpDouble(a.arch, b.arch, x)!,
      head: neck + Offset(sin(tip), cos(tip)) * (Body.neck + Body.head),
      arms: (
        arm(shoulders.$1, mix(from.$1, to.$1), -1),
        arm(shoulders.$2, mix(from.$2, to.$2), 1),
      ),
      legs: (
        leg(hips.$1, mix(a.feet.$1, b.feet.$1), -1,
            lerpDouble(a.bend.$1, b.bend.$1, x)!),
        leg(hips.$2, mix(a.feet.$2, b.feet.$2), 1,
            lerpDouble(a.bend.$2, b.bend.$2, x)!),
      ),
    );
  }

  /// Where the hands really are in a pose.
  (Offset, Offset) _root(Pose p) {
    if (p.planted) return p.hands;
    final (_, s, _) = _trunk(p.hip, p.lean);
    return (s.$1 + p.hands.$1, s.$2 + p.hands.$2);
  }

  (Offset, (Offset, Offset), (Offset, Offset)) _trunk(Offset hip, double lean) {
    final a = lean * pi / 180;
    final up = Offset(sin(a), cos(a));
    final neck = hip + up * Body.torso;
    if (view == MotionView.side) return (neck, (neck, neck), (hip, hip));
    final across = Offset(cos(a), -sin(a));
    return (
      neck,
      (neck - across * Body.shoulders, neck + across * Body.shoulders),
      (hip - across * Body.hips, hip + across * Body.hips),
    );
  }

  static Limb _limb(Offset root, Offset end, double a, double b, double fold) {
    var reach = end - root;
    var d = reach.distance;
    final most = (a + b) * .999, least = (a - b).abs() + .02;
    if (d < 1e-6) {
      reach = const Offset(0, -1);
      d = 1;
    }
    final length = d.clamp(least, most);
    final way = reach / d;
    final along = (a * a - b * b + length * length) / (2 * length);
    final off = sqrt(max(0, a * a - along * along));
    // To the forward side of the limb when it hangs straight down.
    final aside = Offset(-way.dy, way.dx) * fold;
    return Limb(
      root,
      root + way * along + aside * off,
      root + way * length,
    );
  }

  /// Everything the figure passes through, so it can be framed once.
  Rect get bounds {
    var box = const Rect.fromLTRB(-.3, 0, .3, .5);
    for (var i = 0; i < 24; i++) {
      for (final p in at(i / 24).points) {
        box = box.expandToInclude(Rect.fromCircle(center: p, radius: .05));
      }
    }
    Rect add(double l, double t, double r, double b) =>
        box.expandToInclude(Rect.fromLTRB(l, t, r, b));
    if (props.contains(Prop.chair)) {
      box = add(propX - .25, 0, propX + .25, .8);
    }
    if (props.contains(Prop.table)) box = add(propX, 0, propX + .4, .6);
    if (anchor case final a?) {
      box = add(a.dx - .04, a.dy - .04, a.dx + .04, a.dy + .04);
    }
    if (props.contains(Prop.barbell) || props.contains(Prop.backBarbell)) {
      box = view == MotionView.front
          ? add(-.72, 0, .72, box.bottom + .08)
          : box.inflate(.08);
      box = Rect.fromLTRB(box.left, 0, box.right, box.bottom);
    }
    if (props.contains(Prop.seat)) box = add(propX - .3, 0, propX + .25, 1.05);
    if (props.contains(Prop.legPress)) box = add(-.75, 0, 1.05, 1.1);
    if (props.contains(Prop.treadmill)) box = add(-.6, 0, .75, 1.2);
    if (props.contains(Prop.bike)) box = add(-.4, 0, .75, 1.25);
    if (props.contains(Prop.rower)) box = add(-.8, 0, 1.05, .9);
    if (props.contains(Prop.wall)) box = add(propX - .03, 0, propX + .03, 1.6);
    return box;
  }
}
