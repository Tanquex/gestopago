import CryptoJS from 'crypto-js';

export function buildWebFaceDescriptor(correo: string): string {
  const normalized = correo.trim().toLowerCase();
  const hash = CryptoJS.SHA256(`GESTOPAGO-FACEID::${normalized}::WEB-BIO-V1`).toString();
  return `FACEID-${hash}`;
}

export async function isPlatformAuthenticatorAvailable(): Promise<boolean> {
  if (typeof window === 'undefined' || !window.PublicKeyCredential) {
    return false;
  }
  try {
    return await window.PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable();
  } catch {
    return false;
  }
}
