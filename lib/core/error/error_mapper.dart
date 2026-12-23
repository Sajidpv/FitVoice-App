import 'dart:io';

import 'package:dio/dio.dart';

import 'failures.dart';

/// Maps raw exceptions to the sealed [Failure] hierarchy (TDD §7).
/// Lives at the edge: the Dio error-mapper interceptor calls [fromDio];
/// repositories call [fromObject] inside Result.guard.
abstract final class ErrorMapper {
  static Failure fromDio(DioException e) {
    // An upstream interceptor (connectivity short-circuit) may have already
    // attached a Failure — pass it through untouched.
    final inner = e.error;
    if (inner is Failure) return inner;

    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const NetworkFailure('Request timed out');
      case DioExceptionType.connectionError:
        return const NetworkFailure.offline();
      case DioExceptionType.badCertificate:
        return const NetworkFailure('TLS certificate could not be verified');
      case DioExceptionType.cancel:
        return const NetworkFailure('Request was cancelled');
      case DioExceptionType.badResponse:
        final code = e.response?.statusCode;
        if (code == 401 || code == 403) {
          return PermissionFailure(
            'Not authorized (HTTP $code)',
            statusCode: code,
          );
        }
        return ServerFailure(
          'Server error (HTTP ${code ?? 'unknown'})',
          statusCode: code,
        );
      case DioExceptionType.unknown:
        if (inner is SocketException) return const NetworkFailure.offline();
        return NetworkFailure(inner?.toString() ?? 'Unknown network error');
    }
  }

  static Failure fromObject(Object error) {
    if (error is Failure) return error;
    if (error is DioException) return fromDio(error);
    if (error is FileSystemException) {
      return CacheFailure('File system error: ${error.message}');
    }
    // Drift/sqlite exceptions arrive here; we avoid importing drift into
    // core/error, so anything unrecognised from the local stack maps to
    // CacheFailure by type-name heuristic, else a generic ServerFailure.
    final typeName = error.runtimeType.toString();
    if (typeName.contains('Sql') || typeName.contains('Drift')) {
      return CacheFailure(error.toString());
    }
    return ServerFailure(error.toString());
  }
}
