import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

import '../services/connectivity_service.dart';
import 'interceptors/connectivity_interceptor.dart';
import 'interceptors/logging_interceptor.dart';
import 'interceptors/retry_interceptor.dart';

/// Builds the single Dio instance for the **CDN / non-Firebase HTTP lane**
/// (TDD §1, §7): exercise media downloads and any future REST imports
/// (e.g. wger). It is *never* used for Firestore, Auth, or FCM — those go
/// through the Firebase SDKs.
///
/// Interceptor order is deliberate:
///   1. [ConnectivityInterceptor] — fail fast when offline.
///   2. [RetryInterceptor] — exponential backoff ×3 on transient failures.
///   3. [LoggingInterceptor] — debug builds only.
///
/// Registered as the app's `Dio` singleton in `RegisterModule.dio`.
abstract final class DioClient {
  /// Base URL for the content CDN. Override per flavour/build:
  ///   flutter run --dart-define=CDN_BASE_URL=https://cdn.example.com/
  static const _cdnBaseUrl = String.fromEnvironment(
    'CDN_BASE_URL',
    defaultValue: 'https://cdn.fitvoice.app/',
  );

  static Dio build({required ConnectivityService connectivity}) {
    final dio = Dio(
      BaseOptions(
        baseUrl: _cdnBaseUrl,
        connectTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
        // CDN serves JSON metadata by default; binary downloads override
        // responseType per request (ResponseType.bytes / dio.download).
        responseType: ResponseType.json,
        headers: const {'Accept': 'application/json'},
      ),
    );

    dio.interceptors.addAll([
      ConnectivityInterceptor(connectivity),
      RetryInterceptor(dio: dio),
      if (kDebugMode) const LoggingInterceptor(),
    ]);

    return dio;
  }
}
