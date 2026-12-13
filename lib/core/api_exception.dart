import 'dart:async';
import 'package:dio/dio.dart';
import 'app_strings.dart';

/// Unified error representation parsed from backend `ErrorResponse` or network failures.
class ApiException implements Exception {
  const ApiException({
    required this.code,
    required this.message,
    this.statusCode,
    this.isNetworkError = false,
    this.isUnauthorized = false,
    this.details,
    this.traceId,
  });

  final String code;
  final String message;
  final int? statusCode;
  final bool isNetworkError;
  final bool isUnauthorized;
  final Map<String, dynamic>? details;
  final String? traceId;

  factory ApiException.fromDio(DioException error) {
    final status = error.response?.statusCode;
    final data = error.response?.data;

    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.connectionError ||
        (error.type == DioExceptionType.unknown && error.response == null)) {
      return const ApiException(
        code: 'NETWORK_ERROR',
        message: AppStrings.networkGeneric,
        isNetworkError: true,
      );
    }

    String code = 'API_ERROR';
    String message = AppStrings.serverGeneric;
    Map<String, dynamic>? details;
    String? traceId;

    if (data is Map<String, dynamic>) {
      code = (data['code'] as String?) ?? code;
      final serverMsg = data['message'] as String?;
      if (serverMsg != null && serverMsg.trim().isNotEmpty) {
        message = serverMsg;
      }
      if (data['details'] is Map<String, dynamic>) {
        details = data['details'] as Map<String, dynamic>;
      }
      traceId = data['traceId'] as String?;
    } else if (status == 401) {
      code = 'UNAUTHORIZED';
      message = AppStrings.sessionExpired;
    } else if (status == 429) {
      code = 'RATE_LIMIT_EXCEEDED';
      message = 'Bạn thao tác quá nhanh, vui lòng thử lại sau ít phút.';
    }

    return ApiException(
      code: code,
      message: message,
      statusCode: status,
      isUnauthorized: status == 401,
      details: details,
      traceId: traceId,
    );
  }

  factory ApiException.fromObject(Object error) {
    if (error is ApiException) return error;
    if (error is DioException) return ApiException.fromDio(error);
    if (error is TimeoutException) {
      return const ApiException(
        code: 'NETWORK_TIMEOUT',
        message: AppStrings.networkGeneric,
        isNetworkError: true,
      );
    }
    return const ApiException(
      code: 'UNKNOWN_ERROR',
      message: AppStrings.serverGeneric,
    );
  }

  @override
  String toString() => 'ApiException($code, status=$statusCode): $message';
}
