import 'dart:math';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import '../storage/secure_storage_service.dart';

/// Servicio de biometría hardware real (Face ID / Touch ID / BiometricPrompt).
/// Nunca aprueba sin validación real del sistema operativo ni genera llaves predecibles por correo.
class BiometricAuthService {
  final LocalAuthentication _localAuth;
  final SecureStorageService _storage;

  BiometricAuthService({
    LocalAuthentication? localAuth,
    SecureStorageService? storage,
  })  : _localAuth = localAuth ?? LocalAuthentication(),
        _storage = storage ?? SecureStorageService();

  Future<List<BiometricType>> getAvailableBiometrics() async {
    try {
      return await _localAuth.getAvailableBiometrics();
    } on PlatformException {
      return const [];
    } catch (_) {
      return const [];
    }
  }

  Future<bool> isDeviceSupported() async {
    try {
      final supported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      final available = await _localAuth.getAvailableBiometrics();
      return supported && canCheck && available.isNotEmpty;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticateWithNativeFaceId({
    String reason = 'Verifica tu identidad biométrica para autorizar la operación',
  }) async {
    try {
      final supported = await isDeviceSupported();
      if (!supported) {
        return false;
      }
      // sensitiveTransaction: false permite que Android BiometricPrompt habilite también
      // desbloqueo facial (Biometric Class 2/3) además de huella digital cuando esté configurado.
      return await _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
          sensitiveTransaction: false,
        ),
      );
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Genera una llave criptográfica aleatoria de 256 bits (HWBIO:<64-hex>)
  /// protegida en KeyChain/KeyStore después de validar biometría hardware real.
  String generateRandomHardwareKey() {
    final rng = Random.secure();
    final bytes = List<int>.generate(32, (_) => rng.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return 'HWBIO:$hex';
  }

  Future<String?> authenticateAndEnroll(String correo) async {
    final ok = await authenticateWithNativeFaceId(
      reason: 'Confirma con rostro o huella para vincular acceso biométrico en este dispositivo',
    );
    if (!ok) return null;
    final key = generateRandomHardwareKey();
    await _storage.saveFaceIdTemplate(correo.trim().toLowerCase(), key);
    return key;
  }

  Future<bool> hasLocalEnrolledKey(String correo) async {
    final normalized = correo.trim().toLowerCase();
    if (normalized.isEmpty || !normalized.contains('@')) return false;
    final supported = await isDeviceSupported();
    if (!supported) return false;
    final storedKey = await _storage.getFaceIdTemplate(normalized);
    return storedKey != null && storedKey.startsWith('HWBIO:');
  }

  Future<String?> authenticateAndReadKey(String correo) async {
    final normalized = correo.trim().toLowerCase();
    final storedKey = await _storage.getFaceIdTemplate(normalized);
    if (storedKey == null || !storedKey.startsWith('HWBIO:')) {
      return null;
    }
    final ok = await authenticateWithNativeFaceId(
      reason: 'Confirma con rostro o huella registrada para continuar',
    );
    if (!ok) return null;
    return storedKey;
  }
}
