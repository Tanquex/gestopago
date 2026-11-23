import axios from 'axios';
import { ENV } from '../config/env';

const STORAGE_TOKEN_KEY = 'gp_web_jwt';
const STORAGE_USER_KEY = 'gp_web_user';

export const sessionStorageUtil = {
  getToken(): string | null {
    return sessionStorage.getItem(STORAGE_TOKEN_KEY);
  },
  setSession(token: string, user: unknown) {
    sessionStorage.setItem(STORAGE_TOKEN_KEY, token);
    sessionStorage.setItem(STORAGE_USER_KEY, JSON.stringify(user));
  },
  getUser<T>(): T | null {
    const raw = sessionStorage.getItem(STORAGE_USER_KEY);
    if (!raw) return null;
    try {
      return JSON.parse(raw) as T;
    } catch {
      return null;
    }
  },
  clear() {
    sessionStorage.removeItem(STORAGE_TOKEN_KEY);
    sessionStorage.removeItem(STORAGE_USER_KEY);
  },
};

export const apiClient = axios.create({
  baseURL: ENV.apiBaseUrl,
  timeout: 65000,
  headers: {
    'Content-Type': 'application/json',
    Accept: 'application/json',
  },
});

let onRevokedHandler: ((reason: string) => void) | null = null;

export function registerSessionRevokedHandler(handler: (reason: string) => void) {
  onRevokedHandler = handler;
}

apiClient.interceptors.request.use((config) => {
  const token = sessionStorageUtil.getToken();
  if (token) {
    config.headers.Authorization = `Bearer ${token}`;
  }
  config.headers['X-Device-Info'] = 'Web Portal React';
  return config;
});

apiClient.interceptors.response.use(
  (response) => response,
  (error) => {
    const status = error?.response?.status;
    const msg = String(error?.response?.data?.mensaje || '');
    if (
      status === 401 &&
      (msg.includes('SESSION_REVOKED') ||
        msg.includes('TOKEN_EXPIRED') ||
        msg.includes('INVALID_SIGNATURE'))
    ) {
      sessionStorageUtil.clear();
      onRevokedHandler?.(
        msg.includes('SESSION_REVOKED')
          ? 'Tu sesión web fue cerrada porque iniciaste sesión en otro dispositivo.'
          : 'Tu sesión expiró. Inicia sesión nuevamente.',
      );
    }
    return Promise.reject(error);
  },
);
