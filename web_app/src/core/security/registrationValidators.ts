import { containsXssPayload } from './inCodeCrypto';

export interface FieldValidationResult {
  valid: boolean;
  error?: string;
  hint?: string;
}

export interface PasswordStrengthResult {
  score: number;
  label: 'Muy débil' | 'Débil' | 'Media' | 'Fuerte' | 'Excelente';
  rules: {
    length: boolean;
    upper: boolean;
    lower: boolean;
    number: boolean;
    symbol: boolean;
  };
  valid: boolean;
}

const NAME_REGEX = /^[a-zA-ZáéíóúÁÉÍÓÚñÑüÜ\s]+$/;
const EMAIL_REGEX = /^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$/;
const CURP_REGEX = /^[A-Z]{4}\d{6}[HM][A-Z]{5}[A-Z0-9]\d$/;
const RFC_REGEX = /^[A-ZÑ&]{3,4}\d{6}[A-Z0-9]{3}$/;
const CP_REGEX = /^\d{5}$/;

function checkXss(value: string, label: string): FieldValidationResult | null {
  if (containsXssPayload(value)) {
    return {
      valid: false,
      error: `El campo ${label} contiene caracteres o código no permitido (protección anti-XSS).`,
    };
  }
  return null;
}

export function validatePersonName(
  value: string,
  label: string,
  required = true,
): FieldValidationResult {
  const xss = checkXss(value, label);
  if (xss) return xss;

  const trimmed = value.trim();
  if (!trimmed) {
    return required ? { valid: false, error: `${label} es obligatorio.` } : { valid: true };
  }
  if (trimmed.length < 2) {
    return { valid: false, error: `${label} debe tener mínimo 2 caracteres.` };
  }
  if (trimmed.length > 52) {
    return { valid: false, error: `${label} no puede exceder 52 caracteres.` };
  }
  if (!NAME_REGEX.test(trimmed)) {
    return { valid: false, error: `${label} solo puede contener letras, acentos y espacios.` };
  }
  return { valid: true };
}

export function validateEmail(value: string): FieldValidationResult {
  const xss = checkXss(value, 'Correo');
  if (xss) return xss;

  const trimmed = value.trim();
  if (!trimmed) {
    return { valid: false, error: 'El correo electrónico es obligatorio.' };
  }
  if (trimmed.length > 100) {
    return { valid: false, error: 'El correo no debe superar 100 caracteres.' };
  }
  if (!EMAIL_REGEX.test(trimmed)) {
    return { valid: false, error: 'Ingresa un correo electrónico válido (ej. usuario@dominio.com).' };
  }
  return { valid: true };
}

export function validateBirthDate(value: string): FieldValidationResult {
  if (!value) {
    return { valid: false, error: 'La fecha de nacimiento es obligatoria.' };
  }
  const birth = new Date(`${value}T00:00:00`);
  if (Number.isNaN(birth.getTime())) {
    return { valid: false, error: 'Fecha de nacimiento inválida.' };
  }
  const today = new Date();
  let age = today.getFullYear() - birth.getFullYear();
  const m = today.getMonth() - birth.getMonth();
  if (m < 0 || (m === 0 && today.getDate() < birth.getDate())) {
    age--;
  }
  if (age < 18) {
    return { valid: false, error: `Debes ser mayor de 18 años (edad actual: ${age} años).` };
  }
  if (age > 100) {
    return { valid: false, error: 'Verifica tu año de nacimiento (máximo 100 años).' };
  }
  return { valid: true, hint: `Edad verificada: ${age} años` };
}

export function validateCurp(value: string, birthDate?: string): FieldValidationResult {
  const xss = checkXss(value, 'CURP');
  if (xss) return xss;

  const clean = value.trim().toUpperCase();
  if (!clean) {
    return { valid: false, error: 'La CURP es obligatoria.' };
  }
  if (clean.length !== 18) {
    return { valid: false, error: `La CURP debe tener exactamente 18 caracteres (${clean.length}/18).` };
  }
  if (!CURP_REGEX.test(clean)) {
    return { valid: false, error: 'Formato RENAPO inválido (ej. PEGJ950515HDFRMN02).' };
  }
  if (birthDate && /^\d{4}-\d{2}-\d{2}$/.test(birthDate)) {
    const expectedYyMmDd = birthDate.slice(2, 4) + birthDate.slice(5, 7) + birthDate.slice(8, 10);
    if (clean.slice(4, 10) !== expectedYyMmDd) {
      return {
        valid: false,
        error: `Los dígitos de fecha (${clean.slice(4, 10)}) no coinciden con tu fecha de nacimiento (${expectedYyMmDd}).`,
      };
    }
  }
  return { valid: true };
}

export function validateRfc(value: string): FieldValidationResult {
  const xss = checkXss(value, 'RFC');
  if (xss) return xss;

  const clean = value.trim().toUpperCase();
  if (!clean) {
    return { valid: false, error: 'El RFC es obligatorio.' };
  }
  if (clean.length < 12 || clean.length > 13) {
    return { valid: false, error: `El RFC debe tener 12 o 13 caracteres (${clean.length}/13).` };
  }
  if (!RFC_REGEX.test(clean)) {
    return { valid: false, error: 'Formato SAT inválido (ej. PEGJ9505151A2).' };
  }
  return { valid: true };
}

export function validatePhone(value: string): FieldValidationResult {
  const clean = value.trim();
  if (!clean) {
    return { valid: false, error: 'El teléfono móvil es obligatorio.' };
  }
  if (!/^\d{10}$/.test(clean)) {
    return { valid: false, error: `Debe tener exactamente 10 dígitos (${clean.length}/10).` };
  }
  if (/^(\d)\1{9}$/.test(clean)) {
    return { valid: false, error: 'Ingresa un número telefónico real (no todos los dígitos iguales).' };
  }
  return { valid: true };
}

export function validateAddressText(
  value: string,
  label: string,
  min = 2,
  max = 100,
): FieldValidationResult {
  const xss = checkXss(value, label);
  if (xss) return xss;

  const trimmed = value.trim();
  if (!trimmed) {
    return { valid: false, error: `${label} es obligatorio.` };
  }
  if (trimmed.length < min || trimmed.length > max) {
    return { valid: false, error: `${label} debe tener entre ${min} y ${max} caracteres.` };
  }
  return { valid: true };
}

export function validatePostalCode(value: string): FieldValidationResult {
  const clean = value.trim();
  if (!clean) {
    return { valid: false, error: 'El código postal es obligatorio.' };
  }
  if (!CP_REGEX.test(clean)) {
    return { valid: false, error: `Debe tener exactamente 5 dígitos (${clean.length}/5).` };
  }
  const num = Number(clean);
  if (num < 1000) {
    return { valid: false, error: 'Código postal mexicano fuera de rango (01000–99999).' };
  }
  return { valid: true };
}

export function validateMoney(
  value: string,
  label: string,
  min: number,
  max: number,
): FieldValidationResult {
  if (value.trim() === '') {
    return min === 0 ? { valid: true } : { valid: false, error: `${label} es obligatorio.` };
  }
  const num = Number(value);
  if (!Number.isFinite(num) || num < min || num > max) {
    return {
      valid: false,
      error: `${label} debe estar entre $${min.toLocaleString('es-MX')} y $${max.toLocaleString('es-MX')} MXN.`,
    };
  }
  return { valid: true };
}

export function evaluatePasswordStrength(password: string): PasswordStrengthResult {
  const rules = {
    length: password.length >= 8 && password.length <= 64,
    upper: /[A-Z]/.test(password),
    lower: /[a-z]/.test(password),
    number: /\d/.test(password),
    symbol: /[@$!%*?&._#-]/.test(password),
  };
  const score = Object.values(rules).filter(Boolean).length;
  const labels: Record<number, PasswordStrengthResult['label']> = {
    0: 'Muy débil',
    1: 'Muy débil',
    2: 'Débil',
    3: 'Media',
    4: 'Fuerte',
    5: 'Excelente',
  };
  const noInvalidChars = /^[A-Za-z\d@$!%*?&._#-]*$/.test(password);
  return {
    score,
    label: labels[score],
    rules,
    valid: score === 5 && noInvalidChars && !containsXssPayload(password),
  };
}
