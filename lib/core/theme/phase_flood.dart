import 'package:material_ui/material_ui.dart';

/// Fills the screen with a phase colour that drains from the top as time
/// passes. The phone is usually on the floor, so the screen itself is the
/// timer: colour says what to do, height says how long is left.
class PhaseFlood extends StatelessWidget {
  const PhaseFlood({
    super.key,
    required this.color,
    required this.spent,
    required this.child,
    this.progress,
  });

  final Color color;

  /// Shown where the colour has drained away.
  final Color spent;

  /// 0 at the start, 1 when time is up; null when there is no clock.
  final double? progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: spent),
        Align(
          alignment: Alignment.bottomCenter,
          child: FractionallySizedBox(
            widthFactor: 1,
            heightFactor: 1 - (progress ?? 0).clamp(0.0, 1.0),
            child: ColoredBox(color: color),
          ),
        ),
        child,
      ],
    );
  }
}
