import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../config/env_config.dart';
import '../error/exceptions.dart';
import '../storage/secure_storage_service.dart';

class DioClient {
  final Dio dio;
  final SecureStorageService storage;
  final VoidCallback? onSessionRevoked;

  DioClient({
    required this.storage,
    this.onSessionRevoked,
    Dio? customDio,
  }) : dio = customDio ??
            Dio(
              BaseOptions(
                baseUrl: EnvConfig.apiBaseUrl,
                connectTimeout: EnvConfig.connectTimeout,
                receiveTimeout: EnvConfig.receiveTimeout,
                headers: const {
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                },
              ),
            ) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await storage.getToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          options.headers['X-Device-Info'] = kIsWeb ? 'Flutter Web' : 'Flutter Mobile';
          handler.next(options);
        },
        onError: (error, handler) async {
          final status = error.response?.statusCode;
          final data = error.response?.data;
          final rawMsg = data is Map ? (data['mensaje']?.toString() ?? '') : '';
          if (status == 401 &&
              (rawMsg.contains('SESSION_REVOKED') ||
                  rawMsg.contains('TOKEN_EXPIRED') ||
                  rawMsg.contains('INVALID_SIGNATURE'))) {
            await storage.clearSession();
            onSessionRevoked?.call();
          }
          handler.next(error);
        },
      ),
    );
  }

  AppException mapDioError(DioException e) {
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      return const UncertainTransactionException(
        message: 'Tiempo de espera agotado. Verifica el estado de la operación antes de reintentar.',
      );
    }

    final status = e.response?.statusCode;
    final data = e.response?.data;
    final message = (data is Map && data['mensaje'] != null)
        ? data['mensaje'].toString()
        : 'Error de comunicación con el servidor.';
    final errorCode = (data is Map && data['errorCode'] != null)
        ? data['errorCode'].toString()
        : null;

    if (status == 409 && errorCode == 'SESSION_ALREADY_ACTIVE') {
      return SessionConflictException(
        message: message,
        activeDevice: data['activeDevice']?.toString() ?? 'Otro dispositivo',
        activeSince: data['activeSince']?.toString(),
      );
    }
    if (status == 401 && message.contains('SESSION_REVOKED')) {
      return const SessionRevokedException();
    }
    if (status == 504) {
      return UncertainTransactionException(message: message);
    }
    return AppException(
      message: _sanitizeErrorMessage(message),
      statusCode: status,
      errorCode: errorCode,
      details: data is Map<String, dynamic> ? data : null,
    );
  }

  String _sanitizeErrorMessage(String raw) {
    // Protección contra exposición de información sensible o trazas técnicas
    if (raw.contains('Exception') && raw.length > 180) {
      return 'Ocurrió un error al procesar la solicitud. Intenta nuevamente.';
    }
    return raw;
  }
}
