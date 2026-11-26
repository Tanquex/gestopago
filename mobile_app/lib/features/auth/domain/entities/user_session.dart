import 'package:equatable/equatable.dart';

class UserSession extends Equatable {
  final String token;
  final String correo;
  final int? clienteId;
  final String nombreCliente;
  final String numCuenta;
  final double saldoDisponible;
  final String sessionId;
  final bool faceIdEnabled;
  final bool webFaceIdEnabled;
  final bool mobileBiometricEnabled;

  const UserSession({
    required this.token,
    required this.correo,
    this.clienteId,
    required this.nombreCliente,
    required this.numCuenta,
    required this.saldoDisponible,
    required this.sessionId,
    required this.faceIdEnabled,
    this.webFaceIdEnabled = false,
    this.mobileBiometricEnabled = false,
  });

  UserSession copyWith({
    double? saldoDisponible,
    bool? faceIdEnabled,
    bool? webFaceIdEnabled,
    bool? mobileBiometricEnabled,
  }) {
    return UserSession(
      token: token,
      correo: correo,
      clienteId: clienteId,
      nombreCliente: nombreCliente,
      numCuenta: numCuenta,
      saldoDisponible: saldoDisponible ?? this.saldoDisponible,
      sessionId: sessionId,
      faceIdEnabled: faceIdEnabled ?? this.faceIdEnabled,
      webFaceIdEnabled: webFaceIdEnabled ?? this.webFaceIdEnabled,
      mobileBiometricEnabled: mobileBiometricEnabled ?? this.mobileBiometricEnabled,
    );
  }

  @override
  List<Object?> get props => [
        token,
        correo,
        clienteId,
        numCuenta,
        saldoDisponible,
        sessionId,
        faceIdEnabled,
        webFaceIdEnabled,
        mobileBiometricEnabled,
      ];
}

class PreAuthChallenge extends Equatable {
  final String preAuthToken;
  final String correo;
  final String? totpSecret;
  final String? otpauthUri;
  final String? demoCurrentOtpHint;
  final bool faceIdEnabled;
  final bool webFaceIdEnabled;
  final bool mobileBiometricEnabled;

  const PreAuthChallenge({
    required this.preAuthToken,
    required this.correo,
    this.totpSecret,
    this.otpauthUri,
    this.demoCurrentOtpHint,
    required this.faceIdEnabled,
    this.webFaceIdEnabled = false,
    this.mobileBiometricEnabled = false,
  });

  @override
  List<Object?> get props => [
        preAuthToken,
        correo,
        totpSecret,
        demoCurrentOtpHint,
        faceIdEnabled,
        webFaceIdEnabled,
        mobileBiometricEnabled,
      ];
}

class RegistrationResult extends Equatable {
  final int? clienteId;
  final String correo;
  final String nombreCompleto;
  final String numCuenta;
  final double saldoDisponible;
  final String totpSecret;
  final String otpauthUri;
  final String mensaje;

  const RegistrationResult({
    this.clienteId,
    required this.correo,
    required this.nombreCompleto,
    required this.numCuenta,
    required this.saldoDisponible,
    required this.totpSecret,
    required this.otpauthUri,
    required this.mensaje,
  });

  @override
  List<Object?> get props => [clienteId, correo, numCuenta, totpSecret];
}
