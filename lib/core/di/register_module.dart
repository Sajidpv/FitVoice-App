import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:injectable/injectable.dart';

import '../database/app_database.dart';
import '../network/dio_client.dart';
import '../services/connectivity_service.dart';

/// Third-party / factory-built singletons that injectable can't construct
/// by annotation alone.
@module
abstract class RegisterModule {
  @lazySingleton
  Connectivity get connectivityPlugin => Connectivity();

  @lazySingleton
  AppDatabase get appDatabase => AppDatabase.open();

  /// The CDN/non-Firebase lane ONLY (TDD §7).
  @lazySingleton
  Dio dio(ConnectivityService connectivity) =>
      DioClient.build(connectivity: connectivity);

  /// Encrypted store for the cached entitlement (offline grace anchor).
  @lazySingleton
  FlutterSecureStorage get secureStorage => const FlutterSecureStorage();
}
