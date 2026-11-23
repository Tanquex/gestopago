import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Almacenamiento cifrado mediante Keychain (iOS) / KeyStore (Android).
/// Nunca almacena contraseñas en texto plano ni usa SharedPreferences sin cifrar.
class SecureStorageService {
  static const _kToken = 'gp_jwt_token';
  static const _kCorreo = 'gp_user_email';
  static const _kSessionId = 'gp_session_id';
  static const _kFaceTemplate = 'gp_face_id_template';
  static const _kNumCuenta = 'gp_num_cuenta';

  final FlutterSecureStorage _storage;

  SecureStorageService({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  Future<void> saveSession({
    required String token,
    required String correo,
    required String sessionId,
    String? numCuenta,
  }) async {
    await _storage.write(key: _kToken, value: token);
    await _storage.write(key: _kCorreo, value: correo);
    await _storage.write(key: _kSessionId, value: sessionId);
    if (numCuenta != null) {
      await _storage.write(key: _kNumCuenta, value: numCuenta);
    }
  }

  Future<String?> getToken() => _storage.read(key: _kToken);
  Future<String?> getCorreo() => _storage.read(key: _kCorreo);
  Future<String?> getSessionId() => _storage.read(key: _kSessionId);
  Future<String?> getNumCuenta() => _storage.read(key: _kNumCuenta);

  Future<void> saveFaceIdTemplate(String correo, String template) async {
    await _storage.write(key: '${_kFaceTemplate}_$correo', value: template);
  }

  Future<String?> getFaceIdTemplate(String correo) =>
      _storage.read(key: '${_kFaceTemplate}_$correo');

  Future<void> clearSession() async {
    await _storage.delete(key: _kToken);
    await _storage.delete(key: _kSessionId);
    await _storage.delete(key: _kNumCuenta);
  }
}
