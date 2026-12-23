/// Sealed failure hierarchy (TDD §7): NetworkFailure, ServerFailure,
/// CacheFailure, PermissionFailure. Repositories and BLoCs pattern-match
/// on these — raw exceptions never cross the data-layer boundary.
sealed class Failure {
  const Failure(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// Connectivity-class problems: offline, timeouts, cancelled requests.
final class NetworkFailure extends Failure {
  const NetworkFailure(super.message, {this.offline = false});

  const NetworkFailure.offline()
      : this('No internet connection', offline: true);

  /// True when we know the device has no connectivity (short-circuit
  /// interceptor or a socket-level refusal) — repositories use this to
  /// fall back to cache silently instead of surfacing an error.
  final bool offline;
}

/// The server responded, but with a non-2xx outcome we can't recover from.
final class ServerFailure extends Failure {
  const ServerFailure(super.message, {this.statusCode});

  final int? statusCode;
}

/// Local persistence failed (drift/sqlite, cache manager, file IO).
final class CacheFailure extends Failure {
  const CacheFailure(super.message);
}

/// Authorization problems: HTTP 401/403, or a platform permission denial
/// surfaced through the network/service layer.
final class PermissionFailure extends Failure {
  const PermissionFailure(super.message, {this.statusCode});

  final int? statusCode;
}
