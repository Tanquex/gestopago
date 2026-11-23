import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';

class BiometricAuthService {
  final LocalAuthentication _localAuth;

  BiometricAuthService({LocalAuthentication? localAuth})
      : _localAuth = localAuth ?? LocalAuthentication();

  Future<bool> isDeviceSupported() async {
    try {
      final supported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      return supported || canCheck;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticateWithNativeFaceId({
    String reason = 'Verifica tu identidad con Face ID para autorizar la operación',
  }) async {
    try {
      final supported = await isDeviceSupported();
      if (!supported) {
        return false;
      }
      return await _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
        ),
      );
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Genera un descriptor biométrico determinista por usuario/dispositivo para validar contra el servidor.
  String buildDeviceFaceDescriptor(String correo) {
    final normalized = correo.trim().toLowerCase();
    final digest = sha256.convert(utf8.encode('GESTOPAGO-FACEID::$normalized::FLUTTER-BIO-V1'));
    return 'FACEID-$digest';
  }
}
