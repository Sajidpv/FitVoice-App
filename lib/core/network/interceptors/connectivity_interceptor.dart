import 'package:dio/dio.dart';

import '../../error/failures.dart';
import '../../services/connectivity_service.dart';

/// Fail-fast offline (TDD §7). When there is no connectivity, the request
/// is rejected before it touches the wire so repositories fall back to the
/// drift cache immediately instead of waiting for a socket timeout.
///
/// The rejection carries a [NetworkFailure.offline] in [DioException.error]
/// so [ErrorMapper.fromDio] passes it straight through, and the rejection
/// is delivered *without* invoking the following error interceptors — the
/// retry interceptor is intentionally skipped, since retrying while still
/// offline is pointless.
class ConnectivityInterceptor extends Interceptor {
  ConnectivityInterceptor(this._connectivity);

  final ConnectivityService _connectivity;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (await _connectivity.isOnline) {
      return handler.next(options);
    }
    // callFollowingErrorInterceptor defaults to false → skips RetryInterceptor.
    handler.reject(
      DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        error: const NetworkFailure.offline(),
        message: 'Offline — request short-circuited before dispatch.',
      ),
    );
  }
}
