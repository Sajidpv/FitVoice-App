import 'dart:math';

import 'package:flutter/painting.dart';

import 'motion.dart';
import 'muscle_glow.dart';

/// Three tones of one material: lit, plain and in shadow.
class _Tone {
  const _Tone(this.light, this.base, this.dark);
  final Color light;
  final Color base;
  final Color dark;

  /// For the arm and leg on the far side.
  _Tone get back => _Tone(
        Color.lerp(base, dark, .55)!,
        dark,
        Color.lerp(dark, const Color(0xFF000000), .22)!,
      );
}

/// Draws a [Figure] as a person in sports clothes. Works in the figure's own
/// units with y up; the canvas is already scaled. The clothes are chosen to
/// stand out on yellow, blue, dark and light screens alike.
class PersonPainter {
  const PersonPainter(this.motion, {this.woman = false});

  final Motion motion;

  /// Longer hair, leggings, and a slightly different build.
  final bool woman;

  static const _skin =
      _Tone(Color(0xFFD79B76), Color(0xFFB97A57), Color(0xFF8C563A));
  static const _green =
      _Tone(Color(0xFF35C9B4), Color(0xFF109A88), Color(0xFF086558));
  static const _berry =
      _Tone(Color(0xFFE884B0), Color(0xFFC2457F), Color(0xFF842653));
  static const _shorts =
      _Tone(Color(0xFF6B7BA0), Color(0xFF46546F), Color(0xFF2C364A));
  _Tone get _shirt => woman ? _berry : _green;
  static const _shoe =
      _Tone(Color(0xFFFFFFFF), Color(0xFFE6EAF0), Color(0xFFA9B3C2));
  static const _hair = Color(0xFF231B18);
  static const _floor = -.0425;

  void paint(Canvas canvas, Figure f, {MuscleGlow? glow}) {
    final side = motion.view == MotionView.side;
    if (side) {
      _arm(canvas, f.arms.$2, back: true);
      _leg(canvas, f.legs.$2, back: true);
      _neck(canvas, f);
      _leg(canvas, f.legs.$1);
      glow?.legs(canvas, f);
      _torsoSide(canvas, f);
      glow?.trunk(canvas, f);
      _headSide(canvas, f);
      _arm(canvas, f.arms.$1);
      glow?.arms(canvas, f);
    } else {
      final up = _unit(f.neck - f.hip);
      _leg(canvas, f.legs.$1, turn: -1);
      _leg(canvas, f.legs.$2, turn: 1);
      _neck(canvas, f);
      // The shoulders run into the shirt; the forearms may cross it.
      _upper(canvas, f.arms.$1);
      _upper(canvas, f.arms.$2);
      glow?.legs(canvas, f);
      _torsoFront(canvas, f, up);
      glow?.trunk(canvas, f);
      _headFront(canvas, f);
      for (final arm in [f.arms.$1, f.arms.$2]) {
        _outline(canvas, _part(arm.joint, arm.end, _forearm), _skin);
        _drawPart(canvas, arm.root, arm.joint, const [
          (.62, .043, .043),
          (.80, .040, .040),
          (1, .037, .037),
        ], _skin, outline: false);
        _lower(canvas, arm);
      }
      glow?.arms(canvas, f);
    }
  }

  /// A warm glow low in the pelvis; [strength] is 0 to 1.
  void squeeze(Canvas canvas, Figure f, double strength) {
    final up = _unit(f.neck - f.hip);
    final at = f.hip - up * .045;
    final radius = .13 - .035 * strength;
    canvas.drawCircle(
      at,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFFFF5A3C).withValues(alpha: .25 + .7 * strength),
            const Color(0xFFFF8A5C).withValues(alpha: .15 + .45 * strength),
            const Color(0x00FF8A5C),
          ],
          stops: const [0, .55, 1],
        ).createShader(Rect.fromCircle(center: at, radius: radius)),
    );
  }

  static Offset _unit(Offset o) {
    final d = o.distance;
    return d < 1e-6 ? const Offset(0, 1) : o / d;
  }

  /// A quarter turn to the person's front, seen from the side.
  static Offset _front(Offset up) => Offset(up.dy, -up.dx);

  // --- shapes

  static Path _smooth(List<Offset> p) {
    final path = Path()..moveTo(p.first.dx, p.first.dy);
    for (var i = 0; i < p.length; i++) {
      final a = p[(i - 1 + p.length) % p.length];
      final b = p[i];
      final c = p[(i + 1) % p.length];
      final d = p[(i + 2) % p.length];
      final c1 = b + (c - a) / 6, c2 = c - (d - b) / 6;
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, c.dx, c.dy);
    }
    return path..close();
  }

  /// A limb part from [a] to [b]. Each step is (how far along, half width on
  /// the front, half width on the back).
  static Path _part(
    Offset a,
    Offset b,
    List<(double, double, double)> steps, {
    double cap = .42,
  }) {
    final way = _unit(b - a);
    final front = Offset(-way.dy, way.dx);
    Offset at(double t) => Offset.lerp(a, b, t)!;
    final (t0, f0, b0) = steps.first;
    final (t1, f1, b1) = steps.last;
    return _smooth([
      at(t0) - way * (f0 + b0) * .42,
      for (final (t, f, _) in steps) at(t) + front * f,
      at(t1) + way * (f1 + b1) * cap,
      for (final (t, _, k) in steps.reversed) at(t) - front * k,
    ]);
  }

  /// Fills with light from the upper left, across the part's own width.
  static void _fill(
    Canvas canvas,
    Path path,
    _Tone tone,
    Offset a,
    Offset b,
    double half, {
    bool outline = true,
  }) {
    if (outline) _outline(canvas, path, tone);
    final way = _unit(b - a);
    var across = Offset(-way.dy, way.dx);
    if (across.dx * -.55 + across.dy * .83 < 0) across = -across;
    final middle = Offset.lerp(a, b, .5)!;
    final box = Rect.fromPoints(
      middle + across * half,
      middle - across * half,
    );
    // Alignment is relative to a box, so give the shader a box of its own.
    final centre = box.center;
    final square = Rect.fromCircle(center: centre, radius: half);
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(across.dx, across.dy),
          end: Alignment(-across.dx, -across.dy),
          colors: [tone.light, tone.base, tone.base, tone.dark],
          stops: const [0, .35, .6, 1],
        ).createShader(square),
    );
  }

  /// Drawn before the fills, so that only the outer edge of a whole limb
  /// shows and not the seams between its parts.
  static void _outline(Canvas canvas, Path path, _Tone tone) =>
      canvas.drawPath(
        path,
        Paint()
          ..color = Color.lerp(tone.dark, const Color(0xFF000000), .25)!
          ..style = PaintingStyle.stroke
          ..strokeWidth = .011
          ..strokeJoin = StrokeJoin.round,
      );

  static void _drawPart(
    Canvas canvas,
    Offset a,
    Offset b,
    List<(double, double, double)> steps,
    _Tone tone, {
    double cap = .42,
    bool outline = true,
  }) {
    final half = steps.map((s) => max(s.$2, s.$3)).reduce(max);
    _fill(
      canvas,
      _part(a, b, steps, cap: cap),
      tone,
      a,
      b,
      half,
      outline: outline,
    );
  }

  static const _shin = [
    (0.0, .050, .048),
    (.12, .050, .054),
    (.32, .044, .066),
    (.60, .036, .046),
    (.88, .030, .031),
    (1.0, .029, .031),
  ];
  static const _thigh = [
    (0.0, .080, .088),
    (.25, .086, .086),
    (.60, .074, .070),
    (.88, .056, .054),
    (1.0, .051, .049),
  ];
  static const _shortLeg = [
    (0.0, .088, .096),
    (.20, .096, .098),
    (.42, .094, .092),
    (.54, .092, .090),
  ];
  static const _upperArm = [
    (0.0, .048, .048),
    (.30, .050, .047),
    (.70, .042, .042),
    (1.0, .037, .037),
  ];
  static const _forearm = [
    (0.0, .037, .037),
    (.25, .043, .040),
    (.65, .032, .031),
    (1.0, .023, .023),
  ];
  static const _sleeve = [
    (0.0, .052, .052),
    (.25, .058, .056),
    (.52, .056, .054),
  ];

  // --- limbs

  /// [turn] is which way the foot points from the front: outwards.
  void _leg(Canvas canvas, Limb l, {bool back = false, double turn = 0}) {
    final skin = back ? _skin.back : _skin;
    final shorts = back ? _shorts.back : _shorts;
    // Outlines first, so that the knee and hip have no seams.
    _outline(canvas, _part(l.joint, l.end, _shin), skin);
    _outline(canvas, _part(l.root, l.joint, _thigh), skin);
    if (woman) {
      // Leggings down to above the ankle.
      _drawPart(canvas, l.joint, l.end, _shin, skin, outline: false);
      _drawPart(
        canvas,
        l.joint,
        Offset.lerp(l.joint, l.end, .84)!,
        _shin,
        shorts,
        cap: .05,
        outline: false,
      );
      _drawPart(canvas, l.root, l.joint, _thigh, shorts, outline: false);
    } else {
      _drawPart(canvas, l.joint, l.end, _shin, skin, outline: false);
      _drawPart(canvas, l.root, l.joint, _thigh, skin, outline: false);
      _drawPart(canvas, l.root, l.joint, _shortLeg, shorts, cap: .05);
    }
    _foot(canvas, l, back ? _shoe.back : _shoe, turn);
  }

  void _foot(Canvas canvas, Limb l, _Tone tone, double turn) {
    final shin = _unit(l.end - l.joint);
    final Offset toe;
    if (turn != 0) {
      // From the front a foot is short; it follows the shin when off the floor.
      final standing = shin.dy < -.55 && l.end.dy < .3;
      toe = standing
          ? _unit(Offset(turn * .75, -.45))
          : _unit(shin + Offset(shin.dy, -shin.dx) * .25);
      final from = l.end - toe * .035;
      final to = l.end + toe * (standing ? .075 : .12);
      final low = min(from.dy, to.dy) - .036;
      final lift = Offset(0, max(0, _floor - low));
      _drawPart(canvas, from + lift, to + lift, const [
        (0, .038, .038),
        (.5, .046, .046),
        (1, .040, .040),
      ], tone);
      return;
    }
    // Square to the shin, towards the person's front.
    var way = Offset(-shin.dy, shin.dx);
    const length = .165;
    // On the floor the sole lies flat, or the toes hold the weight.
    final deepest = l.end.dy + way.dy * length - .02;
    if (deepest < _floor) {
      final fall = ((_floor + .02 - l.end.dy) / length).clamp(-1.0, 1.0);
      final forward = way.dx < -.2 ? -1.0 : 1.0;
      way = Offset(forward * sqrt(max(0, 1 - fall * fall)), fall);
    } else if (l.end.dy < .05 && way.dx > .6) {
      way = const Offset(1, 0);
    }
    final up = Offset(-way.dy, way.dx) * (way.dx < 0 ? -1.0 : 1.0);
    Offset at(double along, double high) => l.end + way * along + up * high;
    final shoe = _smooth([
      at(-.052, .012),
      at(-.030, .034),
      at(.030, .040),
      at(.075, .016),
      at(.130, -.002),
      at(.158, -.020),
      at(.150, -.037),
      at(.050, -.040),
      at(-.045, -.040),
      at(-.060, -.018),
    ]);
    _fill(canvas, shoe, tone, at(-.05, 0), at(.15, 0), .045);
    canvas.drawLine(
      at(-.045, -.037),
      at(.148, -.037),
      Paint()
        ..color = tone.dark
        ..strokeWidth = .012
        ..strokeCap = StrokeCap.round,
    );
  }

  void _arm(Canvas canvas, Limb l, {bool back = false}) {
    _outline(
      canvas,
      _part(l.joint, l.end, _forearm),
      back ? _skin.back : _skin,
    );
    _upper(canvas, l, back: back);
    _lower(canvas, l, back: back);
  }

  void _upper(Canvas canvas, Limb l, {bool back = false}) {
    final skin = back ? _skin.back : _skin;
    final shirt = back ? _shirt.back : _shirt;
    _drawPart(canvas, l.root, l.joint, _upperArm, skin);
    _drawPart(canvas, l.root, l.joint, _sleeve, shirt,
        cap: .05, outline: false);
    // The hem, which is all that parts the sleeve from the shirt behind it.
    final way = _unit(l.joint - l.root), out = Offset(-way.dy, way.dx);
    final hem = Offset.lerp(l.root, l.joint, .54)!;
    canvas.drawLine(
      hem + out * .052,
      hem - out * .050,
      Paint()
        ..color = shirt.dark
        ..strokeWidth = .010
        ..strokeCap = StrokeCap.round,
    );
  }

  void _lower(Canvas canvas, Limb l, {bool back = false}) {
    final skin = back ? _skin.back : _skin;
    _hand(canvas, l, skin);
    _drawPart(canvas, l.joint, l.end, _forearm, skin, outline: false);
  }

  void _hand(Canvas canvas, Limb l, _Tone skin) {
    final way = _unit(l.end - l.joint);
    final holds = motion.props.any(
      (p) => p == Prop.dumbbells || p == Prop.oneDumbbell,
    );
    if (holds) {
      _drawPart(canvas, l.end - way * .015, l.end + way * .03, const [
        (0, .030, .030),
        (.5, .038, .038),
        (1, .032, .032),
      ], skin);
      return;
    }
    var fingers = way;
    var from = l.end;
    if (motion.view == MotionView.side) {
      final wall = motion.props.contains(Prop.wall) &&
          (l.end.dx - motion.propX).abs() < .08;
      final flat = l.end.dy < .06 && way.dy < -.3 ||
          motion.props.contains(Prop.table) && l.end.dy > .5 && l.end.dy < .7;
      if (wall) {
        fingers = const Offset(.12, .99);
      } else if (flat) {
        fingers = const Offset(1, -.08);
        from = l.end + const Offset(0, -.012);
      }
    }
    _drawPart(canvas, from, from + fingers * .085, const [
      (0, .024, .024),
      (.35, .030, .030),
      (.75, .026, .024),
      (1, .015, .013),
    ], skin);
  }

  // --- trunk

  void _neck(Canvas canvas, Figure f) {
    final up = _unit(f.head - f.neck);
    _drawPart(
      canvas,
      f.neck - up * .02,
      f.head - up * .04,
      const [(0, .052, .052), (.5, .043, .043), (1, .043, .043)],
      _skin,
    );
  }

  void _torsoSide(Canvas canvas, Figure f) {
    final up = _unit(f.neck - f.hip), front = _front(up);
    // Rounding or hollowing is strongest half way up.
    Offset at(double high, double out) =>
        f.hip +
        up * high +
        front * (out - f.arch * sin((high / Body.torso).clamp(0, 1) * pi));
    // Seat and waistband.
    final seat = _smooth([
      at(-.075, .045),
      at(.02, .092),
      at(.105, .086),
      at(.115, -.070),
      at(.03, -.112),
      at(-.055, -.100),
      at(-.095, -.030),
    ]);
    _fill(canvas, seat, _shorts, f.hip, f.neck, .11, outline: false);
    final shirt = _smooth([
      at(.065, .094),
      at(.18, .088),
      at(.31, woman ? .118 : .112),
      at(.40, woman ? .116 : .108),
      at(.475, .062),
      at(.525, .030),
      at(.535, -.030),
      at(.49, -.074),
      at(.38, -.104),
      at(.24, -.086),
      at(.13, -.078),
      at(.065, -.092),
      at(.050, 0),
    ]);
    _fill(canvas, shirt, _shirt, f.hip, f.neck, .115);
  }

  void _torsoFront(Canvas canvas, Figure f, Offset up) {
    final across = _front(up);
    Offset at(double high, double out) => f.hip + up * high + across * out;
    final seat = _smooth([
      at(-.06, 0),
      at(-.07, .10),
      at(.01, .162),
      at(.11, .138),
      at(.12, 0),
      at(.11, -.138),
      at(.01, -.162),
      at(-.07, -.10),
    ]);
    _fill(canvas, seat, _shorts, f.hip, f.neck, .17, outline: false);
    final shirt = _smooth([
      at(.055, 0),
      at(.06, .142),
      at(.17, woman ? .116 : .130),
      at(.31, woman ? .142 : .158),
      at(.42, woman ? .156 : .172),
      at(.50, woman ? .160 : .172),
      at(.545, .085),
      at(.528, .045),
      at(.505, 0),
      at(.528, -.045),
      at(.545, -.085),
      at(.50, woman ? -.160 : -.172),
      at(.42, woman ? -.156 : -.172),
      at(.31, woman ? -.142 : -.158),
      at(.17, woman ? -.116 : -.130),
      at(.06, -.142),
    ]);
    _fill(canvas, shirt, _shirt, f.hip, f.neck, .19);
  }

  // --- head

  void _headSide(Canvas canvas, Figure f) {
    final up = _unit(f.head - f.neck), front = _front(up);
    Offset at(double high, double out) => f.head + up * high + front * out;
    if (woman) {
      // A ponytail when upright. Lying or on all fours it would end up in the
      // floor or the face, so then it is a bun.
      final knot = at(.055, -.100);
      if (up.dy > .8) {
        canvas.drawPath(
          _smooth([
            knot + front * .02,
            knot - front * .035 + const Offset(-.01, .01),
            knot - front * .055 + const Offset(-.01, -.10),
            knot - front * .030 + const Offset(-.004, -.19),
            knot - front * .010 + const Offset(.006, -.12),
          ]),
          Paint()..color = _hair,
        );
      } else {
        canvas.drawCircle(at(.085, -.085), .042, Paint()..color = _hair);
      }
    }
    final face = _smooth([
      at(.112, .010),
      at(.092, .066),
      at(.045, .088),
      at(.022, .084),
      at(-.012, .108),
      at(-.026, .090),
      at(-.052, .088),
      at(-.075, .080),
      at(-.106, .062),
      at(-.098, .010),
      at(-.060, -.050),
      at(.010, -.090),
      at(.080, -.066),
    ]);
    _fill(canvas, face, _skin, f.neck, f.head, .10);
    final hair = _smooth([
      at(.068, .084),
      at(.104, .066),
      at(.124, .010),
      at(.106, -.062),
      at(.040, -.102),
      at(-.040, -.088),
      at(-.066, -.062),
      at(-.030, -.044),
      at(.004, -.010),
      at(.030, .012),
      at(.058, .036),
    ]);
    canvas
      ..drawPath(hair, Paint()..color = _hair)
      ..drawOval(
        Rect.fromCenter(center: at(-.012, -.016), width: .030, height: .040),
        Paint()..color = _skin.dark,
      )
      ..drawOval(
        Rect.fromCenter(center: at(-.012, -.013), width: .020, height: .030),
        Paint()..color = _skin.base,
      )
      ..drawCircle(at(.018, .064), .009, Paint()..color = _hair)
      ..drawLine(
        at(.042, .050),
        at(.046, .080),
        Paint()
          ..color = _hair
          ..strokeWidth = .009
          ..strokeCap = StrokeCap.round,
      )
      ..drawLine(
        at(-.054, .060),
        at(-.052, .084),
        Paint()
          ..color = _skin.dark
          ..strokeWidth = .007
          ..strokeCap = StrokeCap.round,
      );
  }

  void _headFront(Canvas canvas, Figure f) {
    final up = _unit(f.head - f.neck), across = _front(up);
    Offset at(double high, double out) => f.head + up * high + across * out;
    if (woman) {
      canvas.drawPath(
        _smooth([
          at(.126, 0),
          at(.100, .080),
          at(.000, .108),
          at(-.110, .102),
          at(-.150, .070),
          at(-.130, 0),
          at(-.150, -.070),
          at(-.110, -.102),
          at(.000, -.108),
          at(.100, -.080),
        ]),
        Paint()..color = _hair,
      );
    }
    for (final s in [-1, 1]) {
      canvas.drawCircle(at(-.006, s * .086), .017, Paint()..color = _skin.dark);
    }
    final face = _smooth([
      at(.112, 0),
      at(.080, .068),
      at(.010, .086),
      at(-.055, .070),
      at(-.100, .034),
      at(-.110, 0),
      at(-.100, -.034),
      at(-.055, -.070),
      at(.010, -.086),
      at(.080, -.068),
    ]);
    _fill(canvas, face, _skin, f.neck, f.head, .095);
    final hair = _smooth([
      at(.124, 0),
      at(.104, .066),
      at(.030, .094),
      at(.044, .066),
      at(.066, .040),
      at(.058, -.010),
      at(.066, -.044),
      at(.040, -.068),
      at(.030, -.094),
      at(.104, -.066),
    ]);
    canvas.drawPath(hair, Paint()..color = _hair);
    Paint line(Color color, double width) => Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final s in [-1, 1]) {
      canvas
        ..drawCircle(at(.012, s * .034), .009, Paint()..color = _hair)
        ..drawLine(at(.042, s * .022), at(.039, s * .050), line(_hair, .009));
    }
    canvas
      ..drawLine(at(-.022, -.008), at(-.022, .010), line(_skin.dark, .008))
      ..drawPath(
        Path()
          ..moveTo(at(-.052, -.026).dx, at(-.052, -.026).dy)
          ..quadraticBezierTo(
            at(-.068, 0).dx,
            at(-.068, 0).dy,
            at(-.052, .026).dx,
            at(-.052, .026).dy,
          ),
        line(const Color(0xFF7A3F2E), .008),
      );
  }
}
