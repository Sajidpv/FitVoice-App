import 'dart:developer' as developer;

import 'package:dio/dio.dart';

/// Lightweight request/response/error logging (TDD §7). Wired into Dio only
/// when `kDebugMode` is true (see [DioClient.build]), so it never runs in
/// release builds. Uses `dart:developer` rather than `print` so output is
/// structured and strippable.
class LoggingInterceptor extends Interceptor {
  const LoggingInterceptor();

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    developer.log('→ ${options.method} ${options.uri}', name: 'dio');
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    developer.log(
      '← ${response.statusCode} ${response.requestOptions.uri}',
      name: 'dio',
    );
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    developer.log(
      '✗ ${err.type.name} ${err.requestOptions.uri} '
      '(${err.response?.statusCode ?? '-'})',
      name: 'dio',
      error: err,
    );
    handler.next(err);
  }
}
