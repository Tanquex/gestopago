import CryptoJS from 'crypto-js';
import { ENV } from '../config/env';

function generateNonce(): string {
  if (typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function') {
    return `WEB-${crypto.randomUUID()}`;
  }
  return `WEB-${Date.now()}-${Math.random().toString(36).slice(2, 10)}`;
}

/**
 * Cifra el payload dentro del código TypeScript usando AES-256-CBC (PKCS7) + nonce + timestamp.
 * Evita que alguien copie la cadena desde DevTools -> Network y la reenvíe en Postman.
 */
export function encryptWithAntiReplay(
  payload: Record<string, unknown>,
  keyBase64 = ENV.aesKeyBase64,
  ivBase64 = ENV.aesIvBase64,
): string {
  const enriched = {
    ...payload,
    nonce: generateNonce(),
    timestamp: Date.now(),
  };

  const key = CryptoJS.enc.Base64.parse(keyBase64.trim());
  const iv = CryptoJS.enc.Base64.parse(ivBase64.trim());
  const encrypted = CryptoJS.AES.encrypt(JSON.stringify(enriched), key, {
    iv,
    mode: CryptoJS.mode.CBC,
    padding: CryptoJS.pad.Pkcs7,
  });
  return encrypted.toString();
}

export function decryptPlainJson(
  cipherBase64: string,
  keyBase64 = ENV.aesKeyBase64,
  ivBase64 = ENV.aesIvBase64,
): string {
  const key = CryptoJS.enc.Base64.parse(keyBase64.trim());
  const iv = CryptoJS.enc.Base64.parse(ivBase64.trim());
  const decrypted = CryptoJS.AES.decrypt(cipherBase64, key, {
    iv,
    mode: CryptoJS.mode.CBC,
    padding: CryptoJS.pad.Pkcs7,
  });
  return decrypted.toString(CryptoJS.enc.Utf8);
}

/**
 * Detecta patrones típicos de inyección XSS antes de sanitizar o enviar datos.
 */
export function containsXssPayload(value: string): boolean {
  if (!value) return false;
  return /<\s*\/?\s*(script|iframe|svg|img|object|embed|style|link|meta|form|input)|javascript:|vbscript:|data:text\/html|\bon[a-z]{2,}\s*=|[<>]/i.test(
    value,
  );
}

/**
 * Sanitiza entradas para prevenir XSS antes de procesar o mostrar texto.
 */
export function sanitizeInput(value: string): string {
  return value
    .replace(/<\s*script[^>]*>.*?<\s*\/\s*script\s*>/gi, '')
    .replace(/[<>]/g, '')
    .replace(/(javascript|vbscript):/gi, '')
    .trim();
}
