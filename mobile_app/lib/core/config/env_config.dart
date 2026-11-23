import 'package:flutter/foundation.dart';

class EnvConfig {
  EnvConfig._();

  static const String environment = String.fromEnvironment('ENV', defaultValue: 'dev');

  static const String _customBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: '');

  static String get apiBaseUrl {
    if (_customBaseUrl.isNotEmpty) {
      return _customBaseUrl;
    }
    if (kIsWeb) {
      return 'http://localhost:8081';
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      // 10.0.2.2 apunta al localhost de la máquina host desde el emulador Android
      return 'http://10.0.2.2:8081';
    }
    return 'http://localhost:8081';
  }

  // Llaves oficiales PuntoRed / GestoPago parametrizables por --dart-define en producción
  static const String aesKeyBase64 = String.fromEnvironment(
    'AES_KEY_B64',
    defaultValue: 'HPo7OLqB4Fkk4E2yGOtwqw8H5fHR9kNx67OR4g4UdlA=',
  );

  static const String aesIvBase64 = String.fromEnvironment(
    'AES_IV_B64',
    defaultValue: 'p5ldmBPdd/9pjC0bDC/nSg==',
  );

  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 65);
}
