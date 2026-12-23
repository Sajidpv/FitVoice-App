import 'dart:math';

import 'package:dio/dio.dart';

import '../../error/failures.dart';

/// Retries transient CDN failures with exponential backoff (TDD §7:
/// "expo backoff, 3 attempts"). Only safe/transient conditions are retried:
/// timeouts, connection errors, HTTP 429, and 5xx. 4xx (except via the auth
/// mapper) and cancellations are terminal. The offline short-circuit is
/// never retried — it arrives pre-mapped as a [Failure] and is passed on.
///
/// Retries are driven by re-entrancy through [Dio.fetch]; the attempt count
/// rides in `RequestOptions.extra` so the chain terminates at [maxRetries].
class RetryInterceptor extends Interceptor {
  RetryInterceptor({
    required Dio dio,
    this.maxRetries = 3,
    this.baseDelay = const Duration(milliseconds: 300),
    Random? random,
  })  : _dio = dio,
        _random = random ?? Random();

  final Dio _dio;
  final int maxRetries;
  final Duration baseDelay;
  final Random _random;

  static const _attemptKey = 'retry_attempt';

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    // Pre-mapped failures (e.g. the offline short-circuit) are terminal.
    if (err.error is Failure) return handler.next(err);

    final attempt = (err.requestOptions.extra[_attemptKey] as int?) ?? 0;
    if (attempt >= maxRetries || !_isTransient(err)) {
      return handler.next(err);
    }

    final nextAttempt = attempt + 1;
    await Future<void>.delayed(_backoff(nextAttempt));

    final options = err.requestOptions..extra[_attemptKey] = nextAttempt;
    try {
      final response = await _dio.fetch<dynamic>(options);
      handler.resolve(response);
    } on DioException catch (e) {
      // Either exhausted retries or hit a fresh non-transient error; the
      // re-entrant call already routed transient retries through here.
      handler.next(e);
    }
  }

  bool _isTransient(DioException err) {
    switch (err.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
      case DioExceptionType.connectionError:
        return true;
      case DioExceptionType.badResponse:
        final code = err.response?.statusCode ?? 0;
        return code == 429 || (code >= 500 && code < 600);
      case DioExceptionType.badCertificate:
      case DioExceptionType.cancel:
      case DioExceptionType.unknown:
        return false;
    }
  }

  /// Exponential backoff with full jitter: window = base * 2^(n-1), then a
  /// uniform random point inside it. Full jitter avoids retry stampedes.
  Duration _backoff(int attempt) {
    final window = baseDelay.inMilliseconds * pow(2, attempt - 1).toInt();
    return Duration(milliseconds: _random.nextInt(window + 1));
  }
}
