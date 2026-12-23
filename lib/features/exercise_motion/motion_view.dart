import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/catalog/exercise_traits.dart';
import '../../core/di/injection.dart';
import '../../core/settings/workout_preferences.dart';
import '../../core/settings/workout_preferences_store.dart';
import '../profile/domain/user_profile.dart';
import '../profile/profile_service.dart';
import 'motion.dart';
import 'motions.dart';
import 'muscle_glow.dart';
import 'person.dart';

/// How the person is drawn, from the setting and the profile together.
class FigureLook {
  const FigureLook(this.style, {this.woman = false});

  final FigureStyle style;
  final bool woman;

  /// The look last seen, so that a new screen does not begin with another.
  static FigureLook last = const FigureLook(FigureStyle.lines);

  static Stream<FigureLook> watch() {
    WorkoutPreferences? preferences;
    UserProfile? profile;
    var profileRead = false;
    final subscriptions = <StreamSubscription<void>>[];
    late final StreamController<FigureLook> out;
    void send() {
      final p = preferences;
      if (p == null || !profileRead) return;
      final sex = profile?.sex ?? Sex.unspecified;
      last = FigureLook(
        p.figureFor(sexKnown: sex != Sex.unspecified),
        woman: sex == Sex.female,
      );
      out.add(last);
    }

    out = StreamController(
      onListen: () => subscriptions.addAll([
        getIt<WorkoutPreferencesStore>().watch().listen((p) {
          preferences = p;
          send();
        }),
        getIt<ProfileService>().watch().listen((p) {
          profile = p;
          profileRead = true;
          send();
        }),
      ]),
      onCancel: () async {
        for (final s in subscriptions) {
          await s.cancel();
        }
      },
    );
    return out.stream;
  }
}

/// The exercise acted out, over and over. Nothing if there is no drawing of
/// it. Holds still when [playing] is false or the phone asks for no motion.
class ExerciseMotionView extends StatefulWidget {
  const ExerciseMotionView({
    super.key,
    required this.exerciseId,
    required this.color,
    this.name,
    this.playing = true,
  });

  static bool has(String? exerciseId) =>
      exerciseMotions.containsKey(exerciseId);

  final String exerciseId;
  final Color color;
  final String? name;
  final bool playing;

  @override
  State<ExerciseMotionView> createState() => _ExerciseMotionViewState();
}

class _ExerciseMotionViewState extends State<ExerciseMotionView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(vsync: this);
  late Motion? _motion = exerciseMotions[widget.exerciseId];

  final Stream<FigureLook> _looks = FigureLook.watch();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ExerciseMotionView old) {
    super.didUpdateWidget(old);
    if (old.exerciseId != widget.exerciseId) {
      _motion = exerciseMotions[widget.exerciseId];
      _clock
        ..stop()
        ..value = 0;
    }
    _sync();
  }

  void _sync() {
    final motion = _motion;
    final still = MediaQuery.of(context).disableAnimations;
    if (motion == null || !widget.playing || still) {
      _clock.stop();
      if (motion != null && (still || _clock.value == 0)) {
        // The working position says more than standing does.
        _clock.value =
            1 / (motion.poses.length * (motion.otherSide ? 2 : 1));
      }
      return;
    }
    _clock.duration =
        Duration(milliseconds: (motion.seconds * 1000).round());
    if (!_clock.isAnimating) _clock.repeat();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = _motion;
    if (motion == null) return const SizedBox.shrink();
    return Semantics(
      image: true,
      label: 'Animation of ${widget.name ?? 'the exercise'}',
      child: RepaintBoundary(
        child: StreamBuilder<FigureLook>(
          stream: _looks,
          initialData: FigureLook.last,
          builder: (context, snapshot) => CustomPaint(
            painter: MotionPainter(
              motion,
              widget.color,
              _clock,
              style: snapshot.data!.style,
              woman: snapshot.data!.woman,
              muscles: exerciseTraits[widget.exerciseId]?.muscles ?? const [],
            ),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class MotionPainter extends CustomPainter {
  MotionPainter(
    this.motion,
    this.color,
    this.clock, {
    this.style = FigureStyle.lines,
    this.woman = false,
    List<String> muscles = const [],
  })
      : _glow = MuscleGlow(
          muscles,
          motion.view,
          slim: style == FigureStyle.lines,
        ),
        _bounds = motion.bounds,
        super(repaint: clock);

  final Motion motion;
  final Color color;
  final Animation<double> clock;
  final FigureStyle style;
  final bool woman;
  final MuscleGlow _glow;
  final Rect _bounds;

  static const _thick = .085;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final scale = min(
      size.width / (_bounds.width + .16),
      size.height / (_bounds.height + .10),
    );
    final floor = (size.height + (_bounds.height + .10) * scale) / 2 - .05 * scale;
    final middle = size.width / 2 - _bounds.center.dx * scale;
    Offset at(Offset o) => Offset(middle + o.dx * scale, floor - o.dy * scale);

    final thin = Paint()
      ..color = color.withValues(alpha: .42)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .03 * scale
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      at(Offset(_bounds.left, -_thick / 2)),
      at(Offset(_bounds.right, -_thick / 2)),
      thin,
    );
    _props(canvas, at, thin);

    final f = motion.at(clock.value);
    _machines(canvas, at, scale, f, thin);
    if (style == FigureStyle.human) {
      canvas
        ..save()
        ..translate(middle, floor)
        ..scale(scale, -scale);
      _shadow(canvas, f);
      PersonPainter(motion, woman: woman).paint(canvas, f, glow: _glow);
      canvas.restore();
    } else {
      _lines(canvas, at, scale, f);
      canvas
        ..save()
        ..translate(middle, floor)
        ..scale(scale, -scale);
      _glow
        ..legs(canvas, f)
        ..trunk(canvas, f)
        ..arms(canvas, f);
      canvas.restore();
    }
    if (motion.squeeze) {
      // Tighten in the first half, let go in the second.
      final t = clock.value % 1;
      final strength = t < .5 ? sin(pi * min(t * 4, .5)) : max(0.0, 1 - (t - .5) * 5);
      canvas
        ..save()
        ..translate(middle, floor)
        ..scale(scale, -scale);
      PersonPainter(motion).squeeze(canvas, f, strength.clamp(0, 1).toDouble());
      canvas.restore();
    }
    _weights(canvas, at, scale, f);
  }

  void _lines(
    Canvas canvas,
    Offset Function(Offset) at,
    double scale,
    Figure f,
  ) {
    final near = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _thick * scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // Solid but fainter, so limbs that cross stay readable.
    final far = Paint()
      ..color = color.withValues(alpha: .42)
      ..style = PaintingStyle.stroke
      ..strokeWidth = _thick * scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final side = motion.view == MotionView.side;
    void limb(Limb l, Paint paint) => canvas.drawPath(
          Path()
            ..moveTo(at(l.root).dx, at(l.root).dy)
            ..lineTo(at(l.joint).dx, at(l.joint).dy)
            ..lineTo(at(l.end).dx, at(l.end).dy),
          paint,
        );
    limb(f.arms.$2, side ? far : near);
    limb(f.legs.$2, side ? far : near);
    if (!side) {
      canvas
        ..drawLine(at(f.arms.$1.root), at(f.arms.$2.root), near)
        ..drawLine(at(f.legs.$1.root), at(f.legs.$2.root), near);
    }
    canvas
      ..drawLine(at(f.hip), at(f.neck), near)
      ..drawCircle(at(f.head), Body.head * scale, Paint()..color = color);
    limb(f.legs.$1, near);
    limb(f.arms.$1, near);
  }

  /// Where the body is over the floor, so that it stands on it.
  void _shadow(Canvas canvas, Figure f) {
    final xs = [for (final p in f.points) p.dx];
    final left = xs.reduce(min), right = xs.reduce(max);
    canvas.drawOval(
      Rect.fromLTRB(left - .04, -_thick / 2 - .012, right + .06, -_thick / 2 + .012),
      Paint()..color = color.withValues(alpha: .22),
    );
  }

  void _props(Canvas canvas, Offset Function(Offset) at, Paint paint) {
    final x = motion.propX;
    void line(double x1, double y1, double x2, double y2) =>
        canvas.drawLine(at(Offset(x1, y1)), at(Offset(x2, y2)), paint);
    if (motion.props.contains(Prop.wall)) line(x, 0, x, 1.6);
    if (motion.props.contains(Prop.table)) {
      line(x, .57, x + .4, .57);
      line(x + .05, .57, x + .05, 0);
      line(x + .35, .57, x + .35, 0);
    }
    if (motion.props.contains(Prop.chair)) {
      // The back is on the side away from the person.
      final back = x > 0 ? x + .2 : x - .2;
      line(x - .2, .40, x + .2, .40);
      line(x - .2, .40, x - .2, 0);
      line(x + .2, .40, x + .2, 0);
      line(back, .40, back, .8);
    }
  }

  static const _elastic = Color(0xFFE0457B);

  /// What stands behind or is fixed to the person.
  void _machines(
    Canvas canvas,
    Offset Function(Offset) at,
    double scale,
    Figure f,
    Paint thin,
  ) {
    void line(double x1, double y1, double x2, double y2, [double wide = 1]) =>
        canvas.drawLine(
          at(Offset(x1, y1)),
          at(Offset(x2, y2)),
          Paint()
            ..color = thin.color
            ..strokeCap = StrokeCap.round
            ..strokeWidth = thin.strokeWidth * wide,
        );
    void ring(double x, double y, double r, {bool filled = false}) =>
        canvas.drawCircle(
          at(Offset(x, y)),
          r * scale,
          Paint()
            ..color = thin.color
            ..style = filled ? PaintingStyle.fill : PaintingStyle.stroke
            ..strokeWidth = thin.strokeWidth,
        );
    final x = motion.propX;
    final has = motion.props.contains;
    final side = motion.view == MotionView.side;

    if (has(Prop.seat)) {
      final top = f.hip.dy - .10;
      if (side) {
        line(x - .12, top, x + .22, top, 2.4);
        line(x - .15, top + .04, x - .20, top + .56, 2.4);
        line(x + .05, top, x + .05, 0);
        line(x - .15, 0, x + .22, 0);
      } else {
        line(x - .20, top, x + .20, top, 2.4);
        line(x, top, x, 0);
      }
    }
    if (has(Prop.bench)) {
      final top = f.hip.dy - .10;
      final lying = (f.neck.dy - f.hip.dy).abs() < .2;
      final far = lying ? -.72 : -.18;
      line(far, top, .18, top, 2.4);
      line(far + .08, top, far + .08, 0);
      line(.12, top, .12, 0);
    }
    if (has(Prop.legPress)) {
      // The seat follows the back; the plate follows the feet.
      final back = f.neck - f.hip;
      final low = f.hip + Offset(back.dy, -back.dx) * -.20;
      final high = f.neck + Offset(back.dy, -back.dx) * -.20;
      line(low.dx, low.dy, high.dx, high.dy, 2.4);
      line(low.dx, low.dy, low.dx + .1, 0);
      line(high.dx + .05, high.dy - .04, high.dx + .1, 0);
      final foot = f.legs.$1.end;
      line(foot.dx - .06, foot.dy + .22, foot.dx + .13, foot.dy - .14, 2.4);
      line(foot.dx + .05, foot.dy + .02, 1.0, 1.02);
      line(.55, 0, 1.0, 0);
      line(1.0, 0, 1.0, 1.02);
    }
    if (has(Prop.treadmill)) {
      line(-.52, .035, .52, .035, 2.4);
      line(.50, .04, .62, 1.05);
      line(.62, 1.05, .46, 1.02, 1.6);
    }
    if (has(Prop.bike)) {
      final hip = f.hip;
      line(hip.dx - .12, hip.dy - .10, hip.dx + .10, hip.dy - .08, 2.4);
      line(hip.dx, hip.dy - .10, .16, .36);
      line(.16, .36, .46, .80);
      line(.46, .80, .46, 1.10);
      line(-.25, 0, .62, 0);
      line(.16, .36, .16, 0);
      ring(.52, .28, .22);
      line(.46, .80, .52, .28);
    }
    if (has(Prop.rower)) {
      line(-.70, .16, .92, .16, 1.4);
      line(-.66, .16, -.66, 0);
      line(.90, .16, .90, 0);
      line(f.hip.dx - .12, f.hip.dy - .10, f.hip.dx + .12, f.hip.dy - .10, 2.4);
      ring(.92, .42, .20);
      line(.56, .16, .50, .30, 1.6);
    }
    if (has(Prop.highBar)) {
      final hand = f.arms.$1.end;
      if (side) {
        ring(hand.dx, hand.dy, .035, filled: true);
        line(hand.dx, hand.dy, -.45, hand.dy);
        line(-.45, 0, -.45, hand.dy);
      } else {
        line(-.52, hand.dy, .52, hand.dy, 1.6);
        line(-.52, 0, -.52, hand.dy);
        line(.52, 0, .52, hand.dy);
      }
    }
    if (motion.anchor case final a?) {
      final band = has(Prop.band);
      final hands = side ? [f.arms.$1.end] : [f.arms.$1.end, f.arms.$2.end];
      final paint = Paint()
        ..color = band ? _elastic : thin.color
        ..strokeCap = StrokeCap.round
        ..strokeWidth = (band ? .026 : .018) * scale;
      if (!side) {
        // A straight bar between the hands, held from its middle.
        final wide = (hands[1].dx - hands[0].dx) / 2 + .10;
        final y = hands[0].dy;
        line(-wide, y, wide, y, 1.4);
        canvas.drawLine(at(Offset(0, y)), at(a), paint);
      } else {
        canvas.drawLine(at(hands.single), at(a), paint);
      }
      ring(a.dx, a.dy, .035, filled: true);
      if (!side || a.dx.abs() > .5 && !has(Prop.rower)) {
        line(a.dx, a.dy, a.dx, side ? 0 : a.dy + .02);
      }
    }
  }

  void _weights(
    Canvas canvas,
    Offset Function(Offset) at,
    double scale,
    Figure f,
  ) {
    void weight(Offset o, {bool upright = false}) {
      final centre = at(o);
      final paint = Paint()..color = color;
      final long = .20 * scale, plate = .055 * scale, tall = .13 * scale;
      canvas
        ..save()
        ..translate(centre.dx, centre.dy);
      if (upright) canvas.rotate(pi / 2);
      canvas.drawRect(
        Rect.fromCenter(center: Offset.zero, width: long, height: .03 * scale),
        paint,
      );
      for (final x in [-long / 2, long / 2]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(x, 0), width: plate, height: tall),
            Radius.circular(.015 * scale),
          ),
          paint,
        );
      }
      canvas.restore();
    }

    final has = motion.props.contains;
    final side = motion.view == MotionView.side;
    final elastic = Paint()
      ..color = _elastic
      ..strokeCap = StrokeCap.round
      ..strokeWidth = .026 * scale;
    if (has(Prop.band) && motion.anchor == null) {
      canvas.drawLine(at(f.arms.$1.end), at(f.arms.$2.end), elastic);
    }
    if (has(Prop.kneeBand)) {
      canvas.drawLine(at(f.legs.$1.joint), at(f.legs.$2.joint), elastic);
    }
    if (has(Prop.barbell) || has(Prop.backBarbell)) {
      final paint = Paint()..color = color;
      final hand = has(Prop.backBarbell)
          ? f.neck + const Offset(-.06, .02)
          : f.arms.$1.end;
      if (side) {
        // Seen from its end: a plate.
        canvas
          ..drawCircle(
            at(hand),
            .15 * scale,
            Paint()..color = color.withValues(alpha: .30),
          )
          ..drawCircle(
            at(hand),
            .15 * scale,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = .022 * scale,
          )
          ..drawCircle(at(hand), .028 * scale, paint);
      } else {
        final y = hand.dy;
        canvas.drawLine(
          at(Offset(-.68, y)),
          at(Offset(.68, y)),
          Paint()
            ..color = color
            ..strokeWidth = .028 * scale,
        );
        for (final x in [-.60, .60]) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: at(Offset(x, y)),
                width: .06 * scale,
                height: .32 * scale,
              ),
              Radius.circular(.02 * scale),
            ),
            paint,
          );
        }
      }
    }
    if (has(Prop.kettlebell)) {
      final hand = f.arms.$1.end;
      // It hangs from the hands, or flies out in line with the arms.
      final arm = hand - f.arms.$1.joint;
      final way = arm / arm.distance;
      final out = way.dy > -.3 && way.dx > .8 ? way : const Offset(0, -1);
      final ball = hand + out * .12;
      canvas
        ..drawCircle(
          at(hand + out * .035),
          .05 * scale,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = .026 * scale,
        )
        ..drawCircle(at(ball), .085 * scale, Paint()..color = color);
    }
    if (has(Prop.ankleRoller)) {
      final foot = f.legs.$1.end, shin = foot - f.legs.$1.joint;
      final way = shin / shin.distance;
      // In front of the shin to lift it, behind it to pull it down.
      final front = motion.poses.first.feet.$1.dy < motion.poses.last.feet.$1.dy;
      final aside = Offset(-way.dy, way.dx) * (front ? .07 : -.07);
      canvas.drawCircle(
        at(foot - way * .05 + aside),
        .05 * scale,
        Paint()..color = color,
      );
    }
    if (motion.props.contains(Prop.dumbbells)) {
      weight(f.arms.$1.end);
      final both = motion.view == MotionView.front ||
          !motion.props.contains(Prop.chair);
      if (both) weight(f.arms.$2.end);
    }
    if (motion.props.contains(Prop.oneDumbbell)) {
      weight(
        Offset.lerp(f.arms.$1.end, f.arms.$2.end, .5)!,
        upright: true,
      );
    }
    if (motion.props.contains(Prop.hipDumbbell)) {
      weight(f.hip + const Offset(.02, .13));
    }
  }

  @override
  bool shouldRepaint(MotionPainter old) =>
      old.motion != motion || old.color != color || old.style != style ||
      old.woman != woman;
}
