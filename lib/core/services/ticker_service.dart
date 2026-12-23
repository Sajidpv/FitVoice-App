import 'package:injectable/injectable.dart';

/// Periodic heartbeat that tells the engine to recompute from wall clock.
/// The tick itself carries no time information — it is only a "look at the
/// clock now" signal, so a missed/late tick can never corrupt timer math.
@lazySingleton
class TickerService {
  Stream<void> tick(Duration interval) =>
      Stream<void>.periodic(interval, (_) {});
}
