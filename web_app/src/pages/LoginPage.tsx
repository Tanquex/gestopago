import React, { useState } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import {
  AlertTriangle,
  KeyRound,
  Lock,
  Mail,
  ScanFace,
  ShieldCheck,
} from 'lucide-react';
import { apiClient, sessionStorageUtil } from '../core/api/apiClient';
import { encryptWithAntiReplay, sanitizeInput } from '../core/security/inCodeCrypto';
import { PreAuthChallenge, UserSession } from '../core/types';
import { FaceIdScannerModal } from '../components/FaceIdScannerModal';
import { QrCodeBox } from '../components/QrCodeBox';

interface ConflictState {
  correo: string;
  password: string;
  activeDevice: string;
  message: string;
  viaFaceId?: boolean;
  faceIdTemplate?: string;
}

export const LoginPage: React.FC = () => {
  const navigate = useNavigate();
  const location = useLocation();
  const routeNotice = (location.state as { notice?: string } | null)?.notice;

  const [correo, setCorreo] = useState('');
  const [password, setPassword] = useState('');
  const [otp, setOtp] = useState('');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(routeNotice || null);
  const [challenge, setChallenge] = useState<PreAuthChallenge | null>(null);
  const [conflict, setConflict] = useState<ConflictState | null>(null);
  const [faceModalOpen, setFaceModalOpen] = useState(false);
  const [faceMode, setFaceMode] = useState<'login' | '2fa'>('login');

  const handleLogin = async (forceClose = false) => {
    setError(null);
    setLoading(true);
    try {
      const cleanEmail = sanitizeInput(correo).toLowerCase();
      const encryptedPayload = encryptWithAntiReplay({
        correo: cleanEmail,
        password,
        forceClosePreviousSession: forceClose,
        deviceInfo: 'Web Portal React',
      });

      const res = await apiClient.post('/auth/login', {
        correo: cleanEmail,
        forceClosePreviousSession: forceClose,
        deviceInfo: 'Web Portal React',
        encryptedPayload,
      });

      setConflict(null);
      setChallenge({
        preAuthToken: res.data.preAuthToken,
        correo: res.data.correo,
        totpSecret: res.data.totpSecret,
        otpauthUri: res.data.otpauthUri,
        demoCurrentOtpHint: res.data.demoCurrentOtpHint,
        faceIdEnabled: Boolean(res.data.faceIdEnabled),
      });
    } catch (err: unknown) {
      const axiosErr = err as { response?: { status?: number; data?: Record<string, unknown> } };
      const status = axiosErr?.response?.status;
      const data = axiosErr?.response?.data;
      if (status === 409 && data?.errorCode === 'SESSION_ALREADY_ACTIVE') {
        setConflict({
          correo: sanitizeInput(correo).toLowerCase(),
          password,
          activeDevice: String(data.activeDevice || 'Otro dispositivo'),
          message: String(data.mensaje || 'Existe una sesión activa en otro dispositivo.'),
        });
      } else {
        setError(String(data?.mensaje || 'Credenciales inválidas o error de conexión.'));
      }
    } finally {
      setLoading(false);
    }
  };

  const handleVerify2fa = async (useFaceId = false, faceIdProof?: string) => {
    if (!challenge) return;
    setError(null);
    setLoading(true);
    try {
      const encryptedPayload = useFaceId
        ? encryptWithAntiReplay({ useFaceId: true, faceIdProof })
        : encryptWithAntiReplay({ codigoOtp: sanitizeInput(otp) });

      const res = await apiClient.post('/auth/verify-2fa', {
        preAuthToken: challenge.preAuthToken,
        useFaceId,
        deviceInfo: useFaceId ? 'Web Portal (Face ID 128-D)' : 'Web Portal React',
        encryptedPayload,
      });

      const session: UserSession = {
        token: res.data.token,
        correo: res.data.correo,
        clienteId: res.data.clienteId,
        nombreCliente: res.data.nombreCliente,
        numCuenta: res.data.numCuenta,
        saldoDisponible: Number(res.data.saldoDisponible || 0),
        sessionId: res.data.sessionId,
        faceIdEnabled: Boolean(res.data.faceIdEnabled),
      };
      sessionStorageUtil.setSession(session.token, session);
      navigate('/dashboard', { replace: true });
    } catch (err: unknown) {
      const axiosErr = err as { response?: { data?: Record<string, unknown> } };
      setError(String(axiosErr?.response?.data?.mensaje || 'Código 2FA inválido o expirado.'));
    } finally {
      setLoading(false);
    }
  };

  const handleFaceIdSuccess = async (descriptor: string) => {
    setFaceModalOpen(false);
    if (faceMode === '2fa') {
      await handleVerify2fa(true, descriptor);
      return;
    }

    setError(null);
    setLoading(true);
    try {
      const cleanEmail = sanitizeInput(correo).toLowerCase();
      const encryptedPayload = encryptWithAntiReplay({
        correo: cleanEmail,
        faceIdTemplate: descriptor,
        forceClosePreviousSession: false,
        deviceInfo: 'Web Portal (Face ID)',
      });
      const res = await apiClient.post('/auth/face-id/login', {
        correo: cleanEmail,
        faceIdTemplate: descriptor,
        deviceInfo: 'Web Portal (Face ID)',
        encryptedPayload,
      });
      const session: UserSession = {
        token: res.data.token,
        correo: res.data.correo,
        clienteId: res.data.clienteId,
        nombreCliente: res.data.nombreCliente,
        numCuenta: res.data.numCuenta,
        saldoDisponible: Number(res.data.saldoDisponible || 0),
        sessionId: res.data.sessionId,
        faceIdEnabled: true,
      };
      sessionStorageUtil.setSession(session.token, session);
      navigate('/dashboard', { replace: true });
    } catch (err: unknown) {
      const axiosErr = err as { response?: { status?: number; data?: Record<string, unknown> } };
      const status = axiosErr?.response?.status;
      const data = axiosErr?.response?.data;
      if (status === 409 && data?.errorCode === 'SESSION_ALREADY_ACTIVE') {
        setConflict({
          correo: sanitizeInput(correo).toLowerCase(),
          password: '',
          activeDevice: String(data.activeDevice || 'Otro dispositivo'),
          message: String(data.mensaje || 'Existe una sesión activa.'),
          viaFaceId: true,
          faceIdTemplate: descriptor,
        });
      } else {
        setError(String(data?.mensaje || 'No se pudo autenticar con Face ID.'));
      }
    } finally {
      setLoading(false);
    }
  };

  const forceFaceIdLogin = async () => {
    if (!conflict?.faceIdTemplate) return;
    setLoading(true);
    try {
      const encryptedPayload = encryptWithAntiReplay({
        correo: conflict.correo,
        faceIdTemplate: conflict.faceIdTemplate,
        forceClosePreviousSession: true,
        deviceInfo: 'Web Portal (Face ID)',
      });
      const res = await apiClient.post('/auth/face-id/login', {
        correo: conflict.correo,
        faceIdTemplate: conflict.faceIdTemplate,
        forceClosePreviousSession: true,
        deviceInfo: 'Web Portal (Face ID)',
        encryptedPayload,
      });
      const session: UserSession = {
        token: res.data.token,
        correo: res.data.correo,
        clienteId: res.data.clienteId,
        nombreCliente: res.data.nombreCliente,
        numCuenta: res.data.numCuenta,
        saldoDisponible: Number(res.data.saldoDisponible || 0),
        sessionId: res.data.sessionId,
        faceIdEnabled: true,
      };
      sessionStorageUtil.setSession(session.token, session);
      navigate('/dashboard', { replace: true });
    } catch {
      setError('No se pudo cerrar la sesión anterior.');
    } finally {
      setLoading(false);
      setConflict(null);
    }
  };

  return (
    <div className="flex min-h-screen items-center justify-center bg-gradient-to-br from-slate-950 via-slate-900 to-sky-900 p-4">
      <div className="w-full max-w-md rounded-3xl bg-white p-8 shadow-2xl">
        <div className="mx-auto mb-4 flex h-14 w-14 items-center justify-center rounded-2xl bg-sky-100 text-sky-700">
          <ShieldCheck className="h-8 w-8" />
        </div>
        <h1 className="text-center text-2xl font-extrabold text-slate-900">GestoPago Web</h1>
        <p className="mt-1 text-center text-xs text-slate-500">
          Arquitectura Empresarial • Keycloak RS256 • 2FA • AES-256-CBC
        </p>

        {error && (
          <div className="mt-4 rounded-xl border border-red-200 bg-red-50 p-3 text-sm text-red-800">
            {error}
          </div>
        )}

        {!challenge ? (
          <form
            className="mt-6 space-y-4"
            onSubmit={(e) => {
              e.preventDefault();
              handleLogin(false);
            }}
          >
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Correo</label>
              <div className="relative">
                <Mail className="absolute left-3 top-3 h-4 w-4 text-slate-400" />
                <input
                  type="email"
                  required
                  value={correo}
                  onChange={(e) => setCorreo(e.target.value)}
                  className="w-full rounded-xl border border-slate-300 py-2.5 pl-10 pr-3 text-sm focus:border-sky-600 focus:outline-none"
                />
              </div>
            </div>

            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Contraseña</label>
              <div className="relative">
                <Lock className="absolute left-3 top-3 h-4 w-4 text-slate-400" />
                <input
                  type="password"
                  required
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  className="w-full rounded-xl border border-slate-300 py-2.5 pl-10 pr-3 text-sm focus:border-sky-600 focus:outline-none"
                />
              </div>
            </div>

            <button
              type="submit"
              disabled={loading}
              className="w-full rounded-xl bg-sky-600 py-3 text-sm font-bold text-white transition hover:bg-sky-700 disabled:opacity-50"
            >
              {loading ? 'Validando credenciales cifradas...' : 'Iniciar Sesión'}
            </button>

            <button
              type="button"
              disabled={loading}
              onClick={() => {
                if (!correo.trim() || !correo.includes('@')) {
                  setError('Ingresa tu correo electrónico antes de validar con Face ID.');
                  return;
                }
                setError(null);
                setFaceMode('login');
                setFaceModalOpen(true);
              }}
              className="flex w-full items-center justify-center gap-2 rounded-xl border border-slate-300 py-2.5 text-sm font-semibold text-slate-700 hover:bg-slate-50"
            >
              <ScanFace className="h-4 w-4 text-sky-600" />
              Ingresar con Face ID (Cámara 128-D)
            </button>

            <div className="flex items-center justify-between pt-2 text-xs">
              <Link to="/register" className="font-bold text-sky-700 hover:underline">
                Crear cuenta nueva
              </Link>
              <Link to="/recover" className="font-semibold text-slate-500 hover:text-slate-800 hover:underline">
                Recuperar acceso / 2FA
              </Link>
            </div>
          </form>
        ) : (
          <div className="mt-6 space-y-4">
            <div className="rounded-xl bg-sky-50 p-3 text-center text-xs text-sky-900">
              <p className="font-bold">Verificación Multifactor (2FA TOTP en Servidor)</p>
              <p className="mt-1 text-[11px] text-sky-800">
                Escanea el código QR con Google Authenticator o Authy si aún no lo vinculas:
              </p>
              {challenge.otpauthUri && (
                <div className="my-3 flex justify-center">
                  <QrCodeBox value={challenge.otpauthUri} size={148} />
                </div>
              )}
              {challenge.totpSecret && (
                <p className="text-[11px] text-sky-700">
                  Clave de configuración: <span className="font-mono font-bold select-all">{challenge.totpSecret}</span>
                </p>
              )}
            </div>

            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">
                Código TOTP (6 dígitos)
              </label>
              <div className="relative">
                <KeyRound className="absolute left-3 top-3 h-4 w-4 text-slate-400" />
                <input
                  type="text"
                  maxLength={6}
                  value={otp}
                  onChange={(e) => setOtp(e.target.value.replace(/\D/g, ''))}
                  placeholder="000000"
                  className="w-full rounded-xl border border-slate-300 py-2.5 pl-10 pr-3 text-center font-mono text-lg font-bold tracking-widest focus:border-sky-600 focus:outline-none"
                />
              </div>
            </div>

            <button
              type="button"
              disabled={loading || otp.length !== 6}
              onClick={() => handleVerify2fa(false)}
              className="w-full rounded-xl bg-sky-600 py-3 text-sm font-bold text-white hover:bg-sky-700 disabled:opacity-50"
            >
              {loading ? 'Verificando en servidor...' : 'Validar 2FA y Entrar'}
            </button>

            {challenge.faceIdEnabled && (
              <button
                type="button"
                onClick={() => {
                  setFaceMode('2fa');
                  setFaceModalOpen(true);
                }}
                className="flex w-full items-center justify-center gap-2 rounded-xl border border-slate-300 py-2.5 text-sm font-semibold text-slate-700 hover:bg-slate-50"
              >
                <ScanFace className="h-4 w-4 text-sky-600" />
                Completar 2FA con Face ID
              </button>
            )}

            <button
              type="button"
              onClick={() => setChallenge(null)}
              className="w-full text-center text-xs text-slate-500 hover:underline"
            >
              Volver al inicio de sesión
            </button>
          </div>
        )}
      </div>

      {conflict && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/75 p-4">
          <div className="w-full max-w-md rounded-2xl bg-white p-6 shadow-2xl">
            <div className="flex items-center gap-3 text-amber-600">
              <AlertTriangle className="h-6 w-6 shrink-0" />
              <h2 className="text-lg font-bold text-slate-900">Sesión Activa Detectada</h2>
            </div>
            <p className="mt-3 text-sm text-slate-600">{conflict.message}</p>
            <p className="mt-2 rounded-lg bg-amber-50 px-3 py-2 text-xs font-semibold text-amber-900">
              Dispositivo activo: {conflict.activeDevice}
            </p>
            <div className="mt-5 flex justify-end gap-3">
              <button
                type="button"
                onClick={() => setConflict(null)}
                className="rounded-xl px-4 py-2 text-sm font-semibold text-slate-600 hover:bg-slate-100"
              >
                Cancelar
              </button>
              <button
                type="button"
                onClick={() => (conflict.viaFaceId ? forceFaceIdLogin() : handleLogin(true))}
                className="rounded-xl bg-amber-600 px-4 py-2 text-sm font-bold text-white hover:bg-amber-700"
              >
                Finalizar sesión anterior y entrar
              </button>
            </div>
          </div>
        </div>
      )}

      <FaceIdScannerModal
        open={faceModalOpen}
        correo={correo}
        onSuccess={handleFaceIdSuccess}
        onClose={() => setFaceModalOpen(false)}
      />
    </div>
  );
};
