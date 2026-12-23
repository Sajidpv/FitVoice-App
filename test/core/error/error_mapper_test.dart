import 'dart:io';

import 'package:dio/dio.dart';
import 'package:fitvoice/core/error/error_mapper.dart';
import 'package:fitvoice/core/error/failures.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  RequestOptions opts() => RequestOptions(path: '/catalog/exercises.json');

  DioException dioErr(
    DioExceptionType type, {
    int? statusCode,
    Object? error,
  }) =>
      DioException(
        requestOptions: opts(),
        type: type,
        error: error,
        response: statusCode == null
            ? null
            : Response<dynamic>(requestOptions: opts(), statusCode: statusCode),
      );

  group('ErrorMapper.fromDio', () {
    test('all timeout types → NetworkFailure, not flagged offline', () {
      for (final type in const [
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
      ]) {
        final failure = ErrorMapper.fromDio(dioErr(type));
        expect(failure, isA<NetworkFailure>(), reason: '$type');
        expect((failure as NetworkFailure).offline, isFalse, reason: '$type');
        expect(failure.message, 'Request timed out');
      }
    });

    test('connectionError → offline NetworkFailure', () {
      final failure =
          ErrorMapper.fromDio(dioErr(DioExceptionType.connectionError));
      expect(failure, isA<NetworkFailure>());
      expect((failure as NetworkFailure).offline, isTrue);
    });

    test('401 and 403 → PermissionFailure carrying the status code', () {
      for (final code in const [401, 403]) {
        final failure = ErrorMapper.fromDio(
          dioErr(DioExceptionType.badResponse, statusCode: code),
        );
        expect(failure, isA<PermissionFailure>(), reason: 'HTTP $code');
        expect((failure as PermissionFailure).statusCode, code);
      }
    });

    test('5xx → ServerFailure carrying the status code', () {
      final failure = ErrorMapper.fromDio(
        dioErr(DioExceptionType.badResponse, statusCode: 503),
      );
      expect(failure, isA<ServerFailure>());
      expect((failure as ServerFailure).statusCode, 503);
    });

    test('non-auth 4xx (404) → ServerFailure, not PermissionFailure', () {
      final failure = ErrorMapper.fromDio(
        dioErr(DioExceptionType.badResponse, statusCode: 404),
      );
      expect(failure, isA<ServerFailure>());
      expect((failure as ServerFailure).statusCode, 404);
    });

    test('badCertificate → NetworkFailure', () {
      expect(
        ErrorMapper.fromDio(dioErr(DioExceptionType.badCertificate)),
        isA<NetworkFailure>(),
      );
    });

    test('cancel → NetworkFailure', () {
      expect(
        ErrorMapper.fromDio(dioErr(DioExceptionType.cancel)),
        isA<NetworkFailure>(),
      );
    });

    test('unknown wrapping a SocketException → offline NetworkFailure', () {
      final failure = ErrorMapper.fromDio(
        dioErr(
          DioExceptionType.unknown,
          error: const SocketException('connection refused'),
        ),
      );
      expect(failure, isA<NetworkFailure>());
      expect((failure as NetworkFailure).offline, isTrue);
    });

    test('a pre-attached Failure (offline short-circuit) passes through', () {
      const inner = NetworkFailure.offline();
      final failure = ErrorMapper.fromDio(
        dioErr(DioExceptionType.connectionError, error: inner),
      );
      expect(identical(failure, inner), isTrue);
    });
  });

  group('ErrorMapper.fromObject', () {
    test('an existing Failure passes through untouched', () {
      const inner = ServerFailure('boom', statusCode: 500);
      expect(identical(ErrorMapper.fromObject(inner), inner), isTrue);
    });

    test('a DioException is routed to fromDio', () {
      expect(
        ErrorMapper.fromObject(dioErr(DioExceptionType.connectionError)),
        isA<NetworkFailure>(),
      );
    });

    test('FileSystemException → CacheFailure', () {
      expect(
        ErrorMapper.fromObject(const FileSystemException('cannot open db')),
        isA<CacheFailure>(),
      );
    });

    test('a sqlite/drift-named exception → CacheFailure via heuristic', () {
      // Runtime type name contains "Sql" → exercises the local-stack
      // heuristic without importing drift/sqlite into the test.
      expect(ErrorMapper.fromObject(_FakeSqliteException()), isA<CacheFailure>());
    });

    test('an unrecognised error → ServerFailure fallback', () {
      expect(ErrorMapper.fromObject(StateError('weird')), isA<ServerFailure>());
    });
  });
}

class _FakeSqliteException implements Exception {
  @override
  String toString() => 'SqliteException(5): database is locked';
}
