import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestopago_mobile/core/security/in_code_crypto.dart';

void main() {
  const keyB64 = 'HPo7OLqB4Fkk4E2yGOtwqw8H5fHR9kNx67OR4g4UdlA=';
  const ivB64 = 'p5ldmBPdd/9pjC0bDC/nSg==';

  group('InCodeCrypto AES-256-CBC + Anti-Replay', () {
    test('cifra y descifra JSON con nonce y timestamp dentro del código Dart', () {
      final cipher = InCodeCrypto.encryptWithAntiReplay({
        'correo': 'demo@gestopago.com',
        'monto': 100.0,
      });

      expect(cipher, isNotEmpty);
      final plain = InCodeCrypto.decryptPlainJson(
        cipher,
        keyBase64: keyB64,
        ivBase64: ivB64,
      );
      final decoded = jsonDecode(plain) as Map<String, dynamic>;

      expect(decoded['correo'], equals('demo@gestopago.com'));
      expect(decoded['nonce'], startsWith('DART-'));
      expect(decoded['timestamp'], isA<int>());
    });

    test('cada ejecución genera un nonce distinto (anti-replay)', () {
      final c1 = InCodeCrypto.encryptWithAntiReplay({'idProducto': 582});
      final c2 = InCodeCrypto.encryptWithAntiReplay({'idProducto': 582});
      expect(c1, isNot(equals(c2)));
    });
  });
}
