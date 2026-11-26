import 'package:dio/dio.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/security/in_code_crypto.dart';
import '../../../../core/storage/secure_storage_service.dart';
import '../../domain/entities/user_session.dart';
import '../../domain/repositories/auth_repository.dart';

class AuthRepositoryImpl implements AuthRepository {
  final DioClient _client;
  final SecureStorageService _storage;

  AuthRepositoryImpl({required DioClient client, required SecureStorageService storage})
      : _client = client,
        _storage = storage;

  @override
  Future<PreAuthChallenge> login({
    required String correo,
    required String password,
    required bool forceClosePreviousSession,
    required String deviceInfo,
  }) async {
    try {
      // Cifrado dentro del código Dart con nonce + timestamp anti-replay
      final encryptedPayload = InCodeCrypto.encryptWithAntiReplay({
        'correo': correo.trim().toLowerCase(),
        'password': password,
        'forceClosePreviousSession': forceClosePreviousSession,
        'deviceInfo': deviceInfo,
      });

      final response = await _client.dio.post('/auth/login', data: {
        'correo': correo.trim().toLowerCase(),
        'forceClosePreviousSession': forceClosePreviousSession,
        'deviceInfo': deviceInfo,
        'encryptedPayload': encryptedPayload,
      });

      final data = Map<String, dynamic>.from(response.data as Map);
      return PreAuthChallenge(
        preAuthToken: data['preAuthToken']?.toString() ?? '',
        correo: data['correo']?.toString() ?? correo,
        totpSecret: data['totpSecret']?.toString(),
        otpauthUri: data['otpauthUri']?.toString(),
        demoCurrentOtpHint: data['demoCurrentOtpHint']?.toString(),
        faceIdEnabled: data['faceIdEnabled'] == true,
        webFaceIdEnabled: data['webFaceIdEnabled'] == true,
        mobileBiometricEnabled: data.containsKey('mobileBiometricEnabled')
            ? data['mobileBiometricEnabled'] == true
            : data['faceIdEnabled'] == true,
      );
    } on DioException catch (e) {
      throw _client.mapDioError(e);
    }
  }

  @override
  Future<UserSession> verify2fa({
    required String preAuthToken,
    String? codigoOtp,
    bool useFaceId = false,
    String? faceIdProof,
    required String deviceInfo,
  }) async {
    try {
      final encryptedPayload = useFaceId
          ? InCodeCrypto.encryptWithAntiReplay({
              'useFaceId': true,
              'faceIdProof': faceIdProof ?? '',
            })
          : InCodeCrypto.encryptWithAntiReplay({'codigoOtp': codigoOtp?.trim() ?? ''});

      final response = await _client.dio.post('/auth/verify-2fa', data: {
        'preAuthToken': preAuthToken,
        'useFaceId': useFaceId,
        'deviceInfo': deviceInfo,
        'encryptedPayload': encryptedPayload,
      });

      return _persistSessionFromResponse(Map<String, dynamic>.from(response.data as Map));
    } on DioException catch (e) {
      throw _client.mapDioError(e);
    }
  }

  @override
  Future<UserSession> loginWithFaceId({
    required String correo,
    required String faceIdTemplate,
    required bool forceClosePreviousSession,
    required String deviceInfo,
  }) async {
    try {
      final encryptedPayload = InCodeCrypto.encryptWithAntiReplay({
        'correo': correo.trim().toLowerCase(),
        'faceIdTemplate': faceIdTemplate,
        'forceClosePreviousSession': forceClosePreviousSession,
        'deviceInfo': deviceInfo,
      });

      final response = await _client.dio.post('/auth/face-id/login', data: {
        'correo': correo.trim().toLowerCase(),
        'faceIdTemplate': faceIdTemplate,
        'forceClosePreviousSession': forceClosePreviousSession,
        'deviceInfo': deviceInfo,
        'encryptedPayload': encryptedPayload,
      });

      return _persistSessionFromResponse(Map<String, dynamic>.from(response.data as Map));
    } on DioException catch (e) {
      throw _client.mapDioError(e);
    }
  }

  @override
  Future<void> registerFaceId(String faceIdTemplate) async {
    try {
      final correo = await _storage.getCorreo();
      final encryptedPayload = InCodeCrypto.encryptWithAntiReplay({
        'faceIdTemplate': faceIdTemplate,
      });
      await _client.dio.post('/auth/face-id/register', data: {
        'faceIdTemplate': faceIdTemplate,
        'encryptedPayload': encryptedPayload,
      });
      if (correo != null) {
        await _storage.saveFaceIdTemplate(correo, faceIdTemplate);
      }
    } on DioException catch (e) {
      throw _client.mapDioError(e);
    }
  }

  @override
  Future<RegistrationResult> register(Map<String, dynamic> payload) async {
    try {
      final response = await _client.dio.post('/auth/register', data: payload);
      return _mapRegistrationResult(Map<String, dynamic>.from(response.data as Map));
    } on DioException catch (e) {
      throw _client.mapDioError(e);
    }
  }

  @override
  Future<Map<String, dynamic>> checkAvailability({
    String? correo,
    String? curp,
    String? rfc,
    String? telefonoMovil,
  }) async {
    try {
      final response = await _client.dio.get(
        '/auth/check-availability',
        queryParameters: {
          if (correo != null && correo.isNotEmpty) 'correo': correo.trim().toLowerCase(),
          if (curp != null && curp.isNotEmpty) 'curp': curp.trim().toUpperCase(),
          if (rfc != null && rfc.isNotEmpty) 'rfc': rfc.trim().toUpperCase(),
          if (telefonoMovil != null && telefonoMovil.isNotEmpty) 'telefonoMovil': telefonoMovil.trim(),
        },
      );
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (e) {
      throw _client.mapDioError(e);
    }
  }

  @override
  Future<List<Map<String, String>>> fetchEstados() async {
    final res = await _client.dio.get('/api/v1/catalogos-registro/estados');
    return (res.data as List).map((e) => Map<String, String>.from(e as Map)).toList();
  }

  @override
  Future<List<Map<String, String>>> fetchMunicipios(String cveEstado) async {
    final res = await _client.dio.get('/api/v1/catalogos-registro/municipios/$cveEstado');
    return (res.data as List).map((e) => Map<String, String>.from(e as Map)).toList();
  }

  @override
  Future<List<Map<String, String>>> fetchColonias(String cveEstado, String cveMunicipio) async {
    final res = await _client.dio.get('/api/v1/catalogos-registro/colonias/$cveEstado/$cveMunicipio');
    return (res.data as List).map((e) => Map<String, String>.from(e as Map)).toList();
  }

  @override
  Future<Map<String, dynamic>> lookupPostalCode(String cp) async {
    final res = await _client.dio.get('/api/v1/catalogos-registro/codigo-postal/$cp');
    return Map<String, dynamic>.from(res.data as Map);
  }

  @override
  Future<List<Map<String, String>>> searchOcupaciones(String query) async {
    final res = await _client.dio.get('/api/v1/catalogos-registro/ocupaciones', queryParameters: {'q': query});
    return (res.data as List).map((e) => Map<String, String>.from(e as Map)).toList();
  }

  @override
  Future<List<Map<String, String>>> searchEmpresas(String query) async {
    final res = await _client.dio.get('/api/v1/catalogos-registro/empresas', queryParameters: {'q': query});
    return (res.data as List).map((e) => Map<String, String>.from(e as Map)).toList();
  }

  @override
  Future<Map<String, String>> addCustomEmpresa(String nombre) async {
    try {
      final res = await _client.dio.post('/api/v1/catalogos-registro/empresas', data: {'nombre': nombre.trim()});
      return Map<String, String>.from(res.data as Map);
    } on DioException catch (e) {
      throw _client.mapDioError(e);
    }
  }

  @override
  Future<RegistrationResult> recoverAccess({
    required String correo,
    required String curp,
    required String rfc,
    required String newPassword,
  }) async {
    try {
      final cleanEmail = correo.trim().toLowerCase();
      final encryptedPayload = InCodeCrypto.encryptWithAntiReplay({
        'correo': cleanEmail,
        'curp': curp.trim().toUpperCase(),
        'rfc': rfc.trim().toUpperCase(),
        'newPassword': newPassword,
      });
      final response = await _client.dio.post('/auth/recover-access', data: {
        'correo': cleanEmail,
        'encryptedPayload': encryptedPayload,
      });
      return _mapRegistrationResult(Map<String, dynamic>.from(response.data as Map));
    } on DioException catch (e) {
      throw _client.mapDioError(e);
    }
  }

  RegistrationResult _mapRegistrationResult(Map<String, dynamic> data) {
    return RegistrationResult(
      clienteId: (data['clienteId'] as num?)?.toInt(),
      correo: data['correo']?.toString() ?? '',
      nombreCompleto: data['nombreCompleto']?.toString() ?? '',
      numCuenta: data['numCuenta']?.toString() ?? '',
      saldoDisponible: (data['saldoDisponible'] as num?)?.toDouble() ?? 0.0,
      totpSecret: data['totpSecret']?.toString() ?? '',
      otpauthUri: data['otpauthUri']?.toString() ?? '',
      mensaje: data['mensaje']?.toString() ?? '',
    );
  }

  @override
  Future<UserSession?> restoreSession() async {
    final token = await _storage.getToken();
    if (token == null || token.isEmpty) {
      return null;
    }
    try {
      final response = await _client.dio.get('/auth/session-status');
      final data = Map<String, dynamic>.from(response.data as Map);
      if (data['active'] != true) {
        await _storage.clearSession();
        return null;
      }
      return UserSession(
        token: token,
        correo: data['correo']?.toString() ?? '',
        clienteId: (data['clienteId'] as num?)?.toInt(),
        nombreCliente: data['nombreCliente']?.toString() ?? 'Cliente',
        numCuenta: data['numCuenta']?.toString() ?? '',
        saldoDisponible: (data['saldoDisponible'] as num?)?.toDouble() ?? 0.0,
        sessionId: data['sessionId']?.toString() ?? '',
        faceIdEnabled: data['faceIdEnabled'] == true,
        webFaceIdEnabled: data['webFaceIdEnabled'] == true,
        mobileBiometricEnabled: data.containsKey('mobileBiometricEnabled')
            ? data['mobileBiometricEnabled'] == true
            : data['faceIdEnabled'] == true,
      );
    } on DioException catch (e) {
      await _storage.clearSession();
      throw _client.mapDioError(e);
    }
  }

  @override
  Future<void> logout() async {
    try {
      await _client.dio.post('/auth/logout');
    } catch (_) {
      // Limpia almacenamiento local aunque la red falle
    } finally {
      await _storage.clearSession();
    }
  }

  Future<UserSession> _persistSessionFromResponse(Map<String, dynamic> data) async {
    final token = data['token']?.toString() ?? '';
    final correo = data['correo']?.toString() ?? '';
    final sessionId = data['sessionId']?.toString() ?? '';
    final numCuenta = data['numCuenta']?.toString() ?? '';

    await _storage.saveSession(
      token: token,
      correo: correo,
      sessionId: sessionId,
      numCuenta: numCuenta,
    );

    return UserSession(
      token: token,
      correo: correo,
      clienteId: (data['clienteId'] as num?)?.toInt(),
      nombreCliente: data['nombreCliente']?.toString() ?? correo,
      numCuenta: numCuenta,
      saldoDisponible: (data['saldoDisponible'] as num?)?.toDouble() ?? 0.0,
      sessionId: sessionId,
      faceIdEnabled: data['faceIdEnabled'] == true,
      webFaceIdEnabled: data['webFaceIdEnabled'] == true,
      mobileBiometricEnabled: data.containsKey('mobileBiometricEnabled')
          ? data['mobileBiometricEnabled'] == true
          : data['faceIdEnabled'] == true,
    );
  }
}
