import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../domain/training_rank.dart';

/// The body from the front and from behind. Trained parts take on colour and
/// fill out as they gain levels.
class BodyMap extends StatelessWidget {
  const BodyMap({super.key, required this.weeks, required this.woman});

  final Map<BodyPart, double> weeks;
  final bool woman;

  /// One hue, light to dark on a light screen and the other way round on a
  /// dark one, so that more always stands out more.
  static List<Color> ramp(Brightness b) => b == Brightness.light
      ? const [
          Color(0xFFC3CBD6),
          Color(0xFFFFD766),
          Color(0xFFFFB51F),
          Color(0xFFE98A00),
          Color(0xFFBF5F00),
          Color(0xFF8A3B00),
        ]
      : const [
          Color(0xFF465265),
          Color(0xFF7A4A12),
          Color(0xFFA9660F),
          Color(0xFFD98A0B),
          Color(0xFFFFB51F),
          Color(0xFFFFDC7A),
        ];

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Semantics(
      image: true,
      label: 'Body map. ${[
        for (final p in BodyPart.values)
          '${p.label}: ${MuscleLevel.of(weeks[p] ?? 0).label}',
      ].join(', ')}',
      child: AspectRatio(
        aspectRatio: 200 / 222,
        child: CustomPaint(
          painter: BodyMapPainter(
            growth: {
              for (final p in BodyPart.values)
                p: TrainingRank.growth(weeks[p] ?? 0),
            },
            woman: woman,
            brightness: brightness,
          ),
        ),
      ),
    );
  }
}

class BodyMapPainter extends CustomPainter {
  BodyMapPainter({
    required this.growth,
    required this.woman,
    required this.brightness,
  });

  final Map<BodyPart, double> growth;
  final bool woman;
  final Brightness brightness;

  bool get _light => brightness == Brightness.light;
  Color get _skin => _light ? const Color(0xFFDDE2EA) : const Color(0xFF2C3646);
  Color get _edge => _light ? const Color(0xFFAEB8C6) : const Color(0xFF55637A);
  double _g(BodyPart p) => growth[p] ?? 0;

  Color _color(BodyPart p) {
    final ramp = BodyMap.ramp(brightness);
    final at = _g(p) * (ramp.length - 1);
    final i = at.floor().clamp(0, ramp.length - 2);
    return Color.lerp(ramp[i], ramp[i + 1], at - i)!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = min(size.width / 200, size.height / 222);
    canvas
      ..translate((size.width - 200 * s) / 2, (size.height - 222 * s) / 2)
      ..scale(s);
    for (final (x, front) in [(50.0, true), (150.0, false)]) {
      canvas
        ..save()
        ..translate(x, 3);
      _figure(canvas, front);
      canvas.restore();
    }
  }

  /// Both halves, the second mirrored.
  void _both(Canvas canvas, void Function(Canvas) half) {
    for (final side in [1.0, -1.0]) {
      canvas
        ..save()
        ..scale(side, 1);
      half(canvas);
      canvas.restore();
    }
  }

  /// A smooth closed line through [points].
  static Path _smooth(List<Offset> points) {
    final n = points.length;
    final path = Path()..moveTo(points[0].dx, points[0].dy);
    for (var i = 0; i < n; i++) {
      final a = points[(i - 1 + n) % n], b = points[i];
      final c = points[(i + 1) % n], d = points[(i + 2) % n];
      final p = b + (c - a) / 6, q = c - (d - b) / 6;
      path.cubicTo(p.dx, p.dy, q.dx, q.dy, c.dx, c.dy);
    }
    return path..close();
  }

  /// A limb along [line], as wide at each joint as its number says.
  static Path _limb(List<(Offset, double, double)> line) => _smooth([
        for (final (p, out, _) in line) p + Offset(out, 0),
        for (final (p, _, inner) in line.reversed) p - Offset(inner, 0),
      ]);

  void _figure(Canvas canvas, bool front) {
    final shoulders = _g(BodyPart.shoulders), arms = _g(BodyPart.arms);
    final back = _g(BodyPart.back), legs = _g(BodyPart.legs);
    final glutes = _g(BodyPart.glutes), chest = _g(BodyPart.chest);
    final core = _g(BodyPart.core);
    final w = woman ? -2.2 : 0.0;

    // Where the arm hangs, further out on a broader body.
    final ax = 19.8 + w + 4.6 * shoulders + 2.6 * back;
    final arm = _limb([
      (Offset(ax - 1, 40), 3.4 + 4 * shoulders, 5),
      (Offset(ax + 2, 50), 3.8 + 4 * shoulders, 5),
      (Offset(ax + 4.4, 64), 3.3 + 4.4 * arms, 3.6 + 2.8 * arms),
      (Offset(ax + 6.6, 80), 3.5 + .5 * arms, 3.5 + .5 * arms),
      (Offset(ax + 8.4, 90), 3.3 + 2.4 * arms, 3.2 + 1.6 * arms),
      (Offset(ax + 11, 108), 2.4, 2.4),
      (Offset(ax + 12, 115), 3.2, 3),
      (Offset(ax + 12.4, 123), 1.6, 2.2),
    ]);
    final hip = woman ? 1.6 : 0.0;
    final leg = _limb([
      (const Offset(9.5, 106), 7 + hip + 1.4 * glutes, 8.6),
      (const Offset(10, 120), 6.6 + hip + 5 * legs, 7.8 + 1.4 * legs),
      (const Offset(10.6, 136), 5.6 + hip * .6 + 5 * legs, 6 + 2.8 * legs),
      (const Offset(11, 154), 4.8, 4.8),
      (const Offset(11, 163), 4.6, 4.4),
      (const Offset(11.4, 176), 4 + 3.4 * legs, 4.2 + 2.6 * legs),
      (const Offset(11.6, 194), 2.9, 2.9),
      (const Offset(11.8, 203), 3, 2.8),
      (const Offset(13.4, 211), 5, 4),
    ]);
    final waist = (woman ? 11.6 : 14.0) + 1.2 * core;
    final torso = _smooth([
      const Offset(0, 28),
      const Offset(5, 28),
      Offset(6 + shoulders, 35),
      Offset(ax - 3, 38.5),
      Offset(ax + 1, 47),
      Offset(16 + w + 6 * back + 1.6 * chest, 60),
      Offset((waist + 17 + w) / 2 + 4.6 * back - .8, 74),
      Offset(waist, 88),
      Offset(15 + hip + glutes, 101),
      Offset(16.8 + hip + 1.4 * glutes, 112),
      const Offset(0, 118),
      const Offset(-1, 80),
    ]);

    final skin = Paint()..color = _skin;
    final edge = Paint()
      ..color = _edge
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round;
    // First every edge, then every fill, so that no line shows inside.
    final head = Path()
      ..addOval(Rect.fromCenter(center: const Offset(0, 15), width: 18, height: 24));
    canvas.drawPath(head, edge);
    for (final path in [arm, leg, torso]) {
      _both(canvas, (c) => c.drawPath(path, edge));
    }
    for (final path in [arm, leg, torso]) {
      _both(canvas, (c) => c.drawPath(path, skin));
    }
    canvas.drawPath(head, skin);
    _hair(canvas, front);

    if (front) {
      _front(canvas, ax, waist);
    } else {
      _back(canvas, ax, waist);
    }
  }

  void _hair(Canvas canvas, bool front) {
    final hair = Paint()..color = _edge;
    const box = Rect.fromLTRB(-9.6, 2.4, 9.6, 27.5);
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(-20, -8, 20, front ? 11 : 21))
      ..drawOval(box, hair)
      ..restore();
    if (woman) {
      canvas.drawCircle(Offset(0, front ? 1.6 : 6), front ? 4.4 : 5.6, hair);
      if (!front) {
        canvas.drawCircle(
          const Offset(0, 6),
          5.6,
          Paint()
            ..color = _skin
            ..style = PaintingStyle.stroke
            ..strokeWidth = .8,
        );
      }
    }
  }

  /// One muscle on both sides, larger as [part] grows, lit from above.
  void _muscle(Canvas canvas, BodyPart part, Path path, {double most = 1.3}) {
    final g = _g(part);
    final box = path.getBounds();
    final scale = ui.lerpDouble(.8, most, g)!;
    final c = box.center;
    final grown = path.transform(
      (Matrix4.identity()
            ..translateByDouble(c.dx, c.dy, 0, 1)
            ..scaleByDouble(scale, ui.lerpDouble(.94, 1.04, g)!, 1, 1)
            ..translateByDouble(-c.dx, -c.dy, 0, 1))
          .storage,
    );
    final base = _color(part);
    final hsl = HSLColor.fromColor(base);
    Color shade(double by) =>
        hsl.withLightness((hsl.lightness + by).clamp(0, 1)).toColor();
    final paint = Paint()
      ..shader = ui.Gradient.radial(
        c + Offset(-box.width * .12, -box.height * .2),
        box.longestSide * .75,
        [shade(.07 * (.3 + g)), base, shade(-.09 * (.3 + g))],
        [0, .5, 1],
      );
    final gap = Paint()
      ..color = _skin
      ..style = PaintingStyle.stroke
      ..strokeWidth = .9;
    _both(canvas, (canvas) {
      canvas
        ..drawPath(grown, paint)
        ..drawPath(grown, gap);
    });
  }

  static Path _oval(double x, double y, double rx, double ry, [double turn = 0]) {
    final path = Path()
      ..addOval(Rect.fromCenter(center: Offset.zero, width: 2 * rx, height: 2 * ry));
    return path.transform(
      (Matrix4.identity()
            ..translateByDouble(x, y, 0, 1)
            ..rotateZ(turn))
          .storage,
    );
  }

  void _front(Canvas canvas, double ax, double waist) {
    // Sides of the stomach, then the six in the middle.
    _muscle(
      canvas,
      BodyPart.core,
      _smooth([
        const Offset(9, 66),
        Offset(waist + .4, 72),
        Offset(waist - 1.2, 88),
        Offset(waist - 1, 98),
        const Offset(8.4, 101),
      ]),
      most: 1.04,
    );
    for (final (y, h) in [(66.0, 8.0), (75.0, 8.0), (84.0, 8.4)]) {
      _muscle(
        canvas,
        BodyPart.core,
        Path()
          ..addRRect(
            RRect.fromLTRBR(.7, y, 7.4, y + h, const Radius.circular(2.6)),
          ),
        most: 1.02,
      );
    }
    _muscle(
      canvas,
      BodyPart.core,
      _smooth(const [
        Offset(.7, 94),
        Offset(6.6, 94),
        Offset(5.2, 104),
        Offset(.7, 109),
      ]),
      most: 1.02,
    );
    _muscle(
      canvas,
      BodyPart.chest,
      _smooth([
        const Offset(1, 45),
        Offset(9, 42.6),
        Offset(ax - 4.4, 45),
        Offset(ax - 4.6, 55),
        const Offset(11, 62.6),
        const Offset(1.4, 60),
      ]),
      most: 1.07,
    );
    _muscle(
      canvas,
      BodyPart.shoulders,
      _smooth([
        Offset(ax - 6, 39.6),
        Offset(ax + 1, 39),
        Offset(ax + 5, 46),
        Offset(ax + 4.6, 55),
        Offset(ax - 1, 50),
      ]),
    );
    _muscle(canvas, BodyPart.arms, _oval(ax + 4.2, 65, 3.4, 10, -.12), most: 1.75);
    _muscle(canvas, BodyPart.arms, _oval(ax + 8.8, 93, 2.8, 10.4, -.14), most: 1.5);
    _muscle(canvas, BodyPart.legs, _oval(14, 130, 4, 18, .04), most: 1.6);
    _muscle(canvas, BodyPart.legs, _oval(6.8, 139, 3, 13, -.06), most: 1.5);
    _muscle(canvas, BodyPart.legs, _oval(13.6, 176, 2, 13), most: 1.75);
    _muscle(canvas, BodyPart.legs, _oval(8.6, 175, 1.9, 11), most: 1.5);
  }

  void _back(Canvas canvas, double ax, double waist) {
    _muscle(
      canvas,
      BodyPart.back,
      _smooth([
        const Offset(.6, 55),
        Offset(9, 53),
        Offset(ax - 5, 57),
        Offset(16 + (waist - 14), 72),
        const Offset(8, 86),
        const Offset(.6, 92),
      ]),
      most: 1.07,
    );
    _muscle(
      canvas,
      BodyPart.back,
      _smooth([
        const Offset(.5, 32),
        const Offset(4.6, 34),
        Offset(ax - 6, 41),
        const Offset(9, 50),
        const Offset(.5, 66),
      ]),
      most: 1.05,
    );
    _muscle(
      canvas,
      BodyPart.shoulders,
      _smooth([
        Offset(ax - 5.6, 41),
        Offset(ax + 1, 39),
        Offset(ax + 5, 46),
        Offset(ax + 4.4, 54),
        Offset(ax - 2, 50),
      ]),
    );
    _muscle(canvas, BodyPart.core, _oval(4.4, 94, 3, 7), most: 1.1);
    _muscle(canvas, BodyPart.arms, _oval(ax + 5.4, 64, 2.6, 10.6, -.12), most: 1.75);
    _muscle(canvas, BodyPart.arms, _oval(ax + 2, 65, 1.9, 9, -.12), most: 1.5);
    _muscle(canvas, BodyPart.arms, _oval(ax + 8.8, 93, 2.8, 10.4, -.14), most: 1.5);
    _muscle(
      canvas,
      BodyPart.glutes,
      _smooth([
        const Offset(.8, 104),
        const Offset(9, 101),
        Offset(woman ? 17 : 15.4, 108),
        Offset(woman ? 16 : 14.6, 118),
        const Offset(7, 121.5),
        const Offset(.9, 117),
      ]),
      most: 1.1,
    );
    _muscle(canvas, BodyPart.legs, _oval(13.6, 138, 3.4, 14.6, .03), most: 1.6);
    _muscle(canvas, BodyPart.legs, _oval(7, 138, 3, 14, -.03), most: 1.5);
    _muscle(canvas, BodyPart.legs, _oval(14, 173, 2.6, 11.4, .02), most: 1.75);
    _muscle(canvas, BodyPart.legs, _oval(8.8, 174, 2.6, 12, -.02), most: 1.55);
  }

  @override
  bool shouldRepaint(BodyMapPainter old) =>
      old.growth != growth || old.woman != woman || old.brightness != brightness;
}
