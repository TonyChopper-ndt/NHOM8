import 'dart:async';
import 'package:dio/dio.dart';
import 'api_exception.dart';
import 'app_config.dart';
import 'formatters.dart';
import 'secure_session_storage.dart';

/// Centralized Dio HTTP client enforcing <= 10s total timeout (3s connect + 7s receive),
/// automatic Bearer JWT attachment, 401 session-expired hook, and Idempotency-Key support.
class ApiClient {
  ApiClient({
    required SecureSessionStorage sessionStorage,
    String? initialBaseUrl,
    void Function()? onUnauthorized,
    Dio? customDio,
  })  : _sessionStorage = sessionStorage,
        _onUnauthorized = onUnauthorized,
        _dio = customDio ??
            Dio(
              BaseOptions(
                baseUrl: initialBaseUrl ?? AppConfig.envDefaultBaseUrl,
                connectTimeout: AppConfig.connectTimeout,
                receiveTimeout: AppConfig.receiveTimeout,
                sendTimeout: AppConfig.sendTimeout,
                headers: const <String, dynamic>{
                  'Content-Type': 'application/json; charset=utf-8',
                  'Accept': 'application/json',
                },
              ),
            ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final isPublicAuth = options.path.endsWith('/auth/login') ||
              options.path.endsWith('/auth/register');
          if (!isPublicAuth && options.headers['Authorization'] == null) {
            final token = await _sessionStorage.readToken();
            if (token != null && token.isNotEmpty) {
              options.headers['Authorization'] = 'Bearer $token';
            }
          }
          handler.next(options);
        },
        onError: (error, handler) {
          final status = error.response?.statusCode;
          final path = error.requestOptions.path;
          final isPublicAuth = path.endsWith('/auth/login') ||
              path.endsWith('/auth/register');
          if (status == 401 && !isPublicAuth) {
            _onUnauthorized?.call();
          }
          handler.next(error);
        },
      ),
    );
  }

  final Dio _dio;
  final SecureSessionStorage _sessionStorage;
  void Function()? _onUnauthorized;

  String get baseUrl => _dio.options.baseUrl;

  void updateBaseUrl(String newBaseUrl) {
    _dio.options.baseUrl = newBaseUrl;
  }

  void setUnauthorizedHandler(void Function()? handler) {
    _onUnauthorized = handler;
  }

  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Duration? receiveTimeoutOverride,
  }) async {
    try {
      final options = receiveTimeoutOverride != null
          ? Options(receiveTimeout: receiveTimeoutOverride)
          : null;
      return await _dio
          .get<T>(path, queryParameters: queryParameters, options: options)
          .timeout(AppConfig.totalDeadline);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    } on TimeoutException catch (e) {
      throw ApiException.fromObject(e);
    }
  }

  Future<Response<T>> post<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? headers,
    String? idempotencyKey,
  }) async {
    try {
      final mergedHeaders = <String, dynamic>{...?headers};
      if (idempotencyKey != null && idempotencyKey.isNotEmpty) {
        mergedHeaders['Idempotency-Key'] = idempotencyKey;
      }
      return await _dio
          .post<T>(
            path,
            data: data,
            options: mergedHeaders.isEmpty ? null : Options(headers: mergedHeaders),
          )
          .timeout(AppConfig.totalDeadline);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    } on TimeoutException catch (e) {
      throw ApiException.fromObject(e);
    }
  }

  String createIdempotencyKey() => AppFormatters.newUuidV4();
}
