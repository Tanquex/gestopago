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

  Future<UserSession?> restoreSession();

  Future<void> logout();
}
