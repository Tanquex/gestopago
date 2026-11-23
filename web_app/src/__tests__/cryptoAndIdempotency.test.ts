import { describe, expect, it } from 'vitest';
import {
  decryptPlainJson,
  encryptWithAntiReplay,
  sanitizeInput,
} from '../core/security/inCodeCrypto';

describe('Seguridad Web en código (AES-256-CBC + Anti-Replay + Anti-XSS)', () => {
  it('cifra payload en código con nonce único y timestamp y permite descifrado', () => {
    const cipher1 = encryptWithAntiReplay({ correo: 'demo@gestopago.com', monto: 100 });
    const cipher2 = encryptWithAntiReplay({ correo: 'demo@gestopago.com', monto: 100 });

    expect(cipher1).not.toBe(cipher2);
    const decoded = JSON.parse(decryptPlainJson(cipher1));
    expect(decoded.correo).toBe('demo@gestopago.com');
    expect(String(decoded.nonce)).toMatch(/^WEB-/);
    expect(typeof decoded.timestamp).toBe('number');
  });

  it('sanitiza etiquetas HTML peligrosas para prevenir XSS', () => {
    expect(sanitizeInput('  <script>alert(1)</script>Telcel  ')).toBe('scriptalert(1)/scriptTelcel');
  });
});
