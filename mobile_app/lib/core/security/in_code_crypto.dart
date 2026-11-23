import 'dart:convert';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:uuid/uuid.dart';
import '../config/env_config.dart';

/// Motor criptográfico dentro del código Dart (AES-256-CBC + PKCS7 + Anti-Replay nonce/timestamp).
/// Impide que un atacante copie una cadena cifrada desde un proxy/DevTools y la reutilice.
class InCodeCrypto {
  static const Uuid _uuid = Uuid();

  static String encryptWithAntiReplay(
    Map<String, dynamic> payload, {
    String? keyBase64,
    String? ivBase64,
  }) {
    final enriched = Map<String, dynamic>.from(payload)
      ..putIfAbsent('nonce', () => 'DART-${_uuid.v4()}')
      ..putIfAbsent('timestamp', () => DateTime.now().millisecondsSinceEpoch);

    final jsonText = jsonEncode(enriched);
    return encryptPlainJson(
      jsonText,
      keyBase64: keyBase64 ?? EnvConfig.aesKeyBase64,
      ivBase64: ivBase64 ?? EnvConfig.aesIvBase64,
    );
  }

  static String encryptPlainJson(
    String plainJson, {
    required String keyBase64,
    required String ivBase64,
  }) {
    final key = enc.Key.fromBase64(keyBase64.trim());
    final iv = enc.IV.fromBase64(ivBase64.trim());
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc, padding: 'PKCS7'));
    final encrypted = encrypter.encrypt(plainJson, iv: iv);
    return encrypted.base64;
  }

  static String decryptPlainJson(
    String cipherBase64, {
    required String keyBase64,
    required String ivBase64,
  }) {
    final key = enc.Key.fromBase64(keyBase64.trim());
    final iv = enc.IV.fromBase64(ivBase64.trim());
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc, padding: 'PKCS7'));
    return encrypter.decrypt64(cipherBase64, iv: iv);
  }
}
