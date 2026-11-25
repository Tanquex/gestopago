import { describe, expect, it } from 'vitest';
import {
  containsXssPayload,
  decryptPlainJson,
  encryptWithAntiReplay,
  sanitizeInput,
} from '../core/security/inCodeCrypto';
import {
  computeEyeAspectRatio,
  descriptorDistance,
  formatAverageDescriptor128,
} from '../core/security/faceGeometry';
import {
  evaluatePasswordStrength,
  validateBirthDate,
  validateCurp,
  validatePersonName,
  validatePhone,
  validatePostalCode,
  validateRfc,
} from '../core/security/registrationValidators';

describe('Seguridad Web en código (AES-256-CBC + Anti-Replay + Anti-XSS + Face ID 128-D)', () => {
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
    expect(sanitizeInput('  <script>alert(1)</script>Telcel  ')).toBe('Telcel');
  });

  it('promedia descriptores neuronales 128-D y calcula distancia euclidiana y EAR', () => {
    const f1 = new Float32Array(128).fill(0.1);
    const f2 = new Float32Array(128).fill(0.12);
    const formatted = formatAverageDescriptor128([f1, f2]);
    expect(formatted.startsWith('VEC128:')).toBe(true);
    expect(formatted.split(',').length).toBe(128);
    expect(descriptorDistance(f1, f2)).toBeGreaterThan(0);

    const openEye = [
      { x: 0, y: 0 },
      { x: 2, y: 3 },
      { x: 4, y: 3 },
      { x: 6, y: 0 },
      { x: 4, y: -3 },
      { x: 2, y: -3 },
    ];
    expect(computeEyeAspectRatio(openEye as never)).toBeCloseTo(1.0, 2);
  });

  it('valida nombre (2-52 chars), edad, CURP/RFC/CP/teléfono, XSS y fortaleza de contraseña', () => {
    expect(validatePersonName('A', 'Nombre').valid).toBe(false);
    expect(validatePersonName('José María', 'Nombre').valid).toBe(true);
    expect(validatePersonName('A'.repeat(52), 'Nombre').valid).toBe(true);
    expect(validatePersonName('A'.repeat(53), 'Nombre').valid).toBe(false);

    expect(containsXssPayload('<img src=x onerror=alert(1)>')).toBe(true);
    expect(validatePersonName('<script>alert(1)</script>', 'Nombre').valid).toBe(false);

    expect(validateBirthDate('2015-01-01').valid).toBe(false);
    expect(validateBirthDate('1995-05-15').valid).toBe(true);
    expect(validateCurp('PEGJ950515HDFRMN02', '1995-05-15').valid).toBe(true);
    expect(validateCurp('PEGJ950515HDFRMN02', '1994-01-01').valid).toBe(false);
    expect(validateRfc('PEGJ9505151A2').valid).toBe(true);
    expect(validatePostalCode('06600').valid).toBe(true);
    expect(validatePostalCode('00010').valid).toBe(false);
    expect(validatePhone('5512345678').valid).toBe(true);
    expect(validatePhone('1111111111').valid).toBe(false);

    expect(evaluatePasswordStrength('weak').valid).toBe(false);
    expect(evaluatePasswordStrength('Password123*').valid).toBe(true);
  });
});
