import '../../domain/entities/user_session.dart';

abstract class AuthRepository {
  Future<PreAuthChallenge> login({
    required String correo,
    required String password,
    required bool forceClosePreviousSession,
    required String deviceInfo,
  });

  Future<UserSession> verify2fa({
    required String preAuthToken,
    String? codigoOtp,
    bool useFaceId = false,
    String? faceIdProof,
    required String deviceInfo,
  });

  Future<UserSession> loginWithFaceId({
    required String correo,
    required String faceIdTemplate,
    required bool forceClosePreviousSession,
    required String deviceInfo,
  });

  Future<void> registerFaceId(String faceIdTemplate);

  Future<RegistrationResult> register(Map<String, dynamic> payload);

  Future<Map<String, dynamic>> checkAvailability({
    String? correo,
    String? curp,
    String? rfc,
    String? telefonoMovil,
  });

  Future<List<Map<String, String>>> fetchEstados();
  Future<List<Map<String, String>>> fetchMunicipios(String cveEstado);
  Future<List<Map<String, String>>> fetchColonias(String cveEstado, String cveMunicipio);
  Future<Map<String, dynamic>> lookupPostalCode(String cp);
  Future<List<Map<String, String>>> searchOcupaciones(String query);
  Future<List<Map<String, String>>> searchEmpresas(String query);
  Future<Map<String, String>> addCustomEmpresa(String nombre);

  Future<RegistrationResult> recoverAccess({
    required String correo,
    required String curp,
    required String rfc,
    required String newPassword,
  });

  Future<UserSession?> restoreSession();

  Future<void> logout();
}
