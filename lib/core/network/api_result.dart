import 'package:dio/dio.dart';

import '../error/error_mapper.dart';
import '../utils/result.dart';

/// HTTP-lane adapter around [Result] (TDD §2 `network/api_result.dart`).
///
/// `core/utils/result.dart` owns the generic `Result.guard` used by every
/// data source; this extension is the Dio-specific convenience on top of
/// it, so CDN repositories return typed `Future<Result<T>>` while failures
/// flow through the sealed [Failure] hierarchy via [ErrorMapper.fromDio].
/// Decoding is the caller's responsibility (kept out of core).
extension DioResult on Dio {
  Future<Result<T>> getResult<T>(
    String path, {
    required T Function(Response<dynamic> response) decode,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await get<dynamic>(
        path,
        queryParameters: queryParameters,
        options: options,
        cancelToken: cancelToken,
      );
      return Ok(decode(response));
    } on DioException catch (e) {
      return Err(ErrorMapper.fromDio(e));
    } on Object catch (e) {
      // Decode/format errors and anything non-Dio.
      return Err(ErrorMapper.fromObject(e));
    }
  }
}
