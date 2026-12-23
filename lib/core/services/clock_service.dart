import 'package:injectable/injectable.dart';

/// Wall-clock source. The timer engine derives ALL elapsed time from this
/// (TDD §5: "recompute on resume — never trust accumulated ticks").
/// Overridden with a fake in tests.
@lazySingleton
class ClockService {
  DateTime now() => DateTime.now();
}
