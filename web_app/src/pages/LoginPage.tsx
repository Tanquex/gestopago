import React, { useEffect, useState } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import {
  AlertTriangle,
  ChevronDown,
  ChevronUp,
  ExternalLink,
  Eye,
  EyeOff,
  KeyRound,
  Lock,
  Mail,
  ScanFace,
} from 'lucide-react';
import { apiClient, sessionStorageUtil } from '../core/api/apiClient';
import { encryptWithAntiReplay, sanitizeInput } from '../core/security/inCodeCrypto';
import { PreAuthChallenge, UserSession } from '../core/types';
import { AuthLayout } from '../components/AuthLayout';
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
  const [showPass, setShowPass] = useState(false);
  const [otp, setOtp] = useState('');
  const [showQrSetup, setShowQrSetup] = useState(false);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(routeNotice || null);
  const [challenge, setChallenge] = useState<PreAuthChallenge | null>(null);
  const [conflict, setConflict] = useState<ConflictState | null>(null);
  const [faceModalOpen, setFaceModalOpen] = useState(false);
  const [faceMode, setFaceMode] = useState<'login' | '2fa'>('login');
  const [webFaceIdAvailable, setWebFaceIdAvailable] = useState(false);
  const [authMethod, setAuthMethod] = useState<'password' | 'faceid'>('password');

  useEffect(() => {
    const cleanEmail = sanitizeInput(correo).trim().toLowerCase();
    if (!cleanEmail || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(cleanEmail)) {
      setWebFaceIdAvailable(false);
      setAuthMethod('password');
      return;
    }
    let cancelled = false;
    const timer = window.setTimeout(async () => {
      try {
        const res = await apiClient.get('/auth/check-availability', {
          params: { correo: cleanEmail },
        });
        if (!cancelled) {
          const hasFace = Boolean(res.data?.webFaceIdEnabled);
          setWebFaceIdAvailable(hasFace);
          if (!hasFace) setAuthMethod('password');
        }
      } catch {
        if (!cancelled) {
          setWebFaceIdAvailable(false);
          setAuthMethod('password');
        }
      }
    }, 300);
    return () => {
      cancelled = true;
      window.clearTimeout(timer);
    };
  }, [correo]);

  const persistAndEnter = (data: UserSession) => {
    const session: UserSession = {
      token: data.token,
      correo: data.correo,
      clienteId: data.clienteId,
      nombreCliente: data.nombreCliente,
      numCuenta: data.numCuenta,
      saldoDisponible: Number(data.saldoDisponible || 0),
      sessionId: data.sessionId,
      faceIdEnabled: Boolean(data.faceIdEnabled),
      webFaceIdEnabled: Boolean(data.webFaceIdEnabled),
      mobileBiometricEnabled: Boolean(data.mobileBiometricEnabled),
    };
    sessionStorageUtil.setSession(session.token, session);
    navigate('/dashboard', { replace: true });
  };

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
      setShowQrSetup(false);
      setChallenge({
        preAuthToken: res.data.preAuthToken,
        correo: res.data.correo,
        totpSecret: res.data.totpSecret,
        otpauthUri: res.data.otpauthUri,
        faceIdEnabled: Boolean(res.data.faceIdEnabled),
        webFaceIdEnabled: Boolean(res.data.webFaceIdEnabled),
        mobileBiometricEnabled: Boolean(res.data.mobileBiometricEnabled),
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

      persistAndEnter(res.data);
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
      persistAndEnter({ ...res.data, faceIdEnabled: true, webFaceIdEnabled: true });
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
      persistAndEnter({ ...res.data, faceIdEnabled: true, webFaceIdEnabled: true });
    } catch {
      setError('No se pudo cerrar la sesión anterior.');
    } finally {
      setLoading(false);
      setConflict(null);
    }
  };

  return (
    <AuthLayout
      title={challenge ? 'Verificación de Seguridad' : 'Bienvenido de nuevo'}
      subtitle={
        challenge
          ? `Ingresa el código temporal de Google Authenticator para ${challenge.correo}`
          : 'Accede con tu correo, contraseña y autenticación en dos pasos.'
      }
    >
      {error && (
        <div className="mb-5 rounded-2xl border border-red-200 bg-red-50/80 px-4 py-3 text-xs font-medium text-red-800">
          {error}
        </div>
      )}

      {!challenge ? (
        <form
          className="space-y-4"
          onSubmit={(e) => {
            e.preventDefault();
            handleLogin(false);
          }}
        >
          <div>
            <label className="mb-1.5 block text-xs font-semibold text-slate-700">
              Correo electrónico
            </label>
            <div className="relative">
              <Mail className="pointer-events-none absolute left-3.5 top-3.5 h-4 w-4 text-slate-400" />
              <input
                type="email"
                required
                autoComplete="email"
                placeholder="nombre@correo.com"
                value={correo}
                onChange={(e) => setCorreo(e.target.value)}
                className="h-11 w-full rounded-xl border border-slate-200 bg-slate-50/50 pl-10 pr-3 text-sm text-slate-900 transition focus:border-slate-900 focus:bg-white focus:outline-none"
              />
            </div>
          </div>

          {webFaceIdAvailable && (
            <div className="grid grid-cols-2 gap-1.5 rounded-xl bg-slate-100 p-1">
              <button
                type="button"
                onClick={() => {
                  setAuthMethod('password');
                  setError(null);
                }}
                className={`flex h-9 items-center justify-center gap-1.5 rounded-lg text-xs font-bold transition ${
                  authMethod === 'password'
                    ? 'bg-white text-slate-900 shadow-sm'
                    : 'text-slate-500 hover:text-slate-800'
                }`}
              >
                <Lock className="h-3.5 w-3.5" />
                Contraseña
              </button>
              <button
                type="button"
                onClick={() => {
                  setAuthMethod('faceid');
                  setError(null);
                }}
                className={`flex h-9 items-center justify-center gap-1.5 rounded-lg text-xs font-bold transition ${
                  authMethod === 'faceid'
                    ? 'bg-white text-slate-900 shadow-sm'
                    : 'text-slate-500 hover:text-slate-800'
                }`}
              >
                <ScanFace className="h-3.5 w-3.5" />
                Face ID
              </button>
            </div>
          )}

          {authMethod === 'password' ? (
            <>
              <div>
                <div className="mb-1.5 flex items-center justify-between">
                  <label className="text-xs font-semibold text-slate-700">Contraseña</label>
                  <Link to="/recover" className="text-xs font-semibold text-slate-500 hover:text-slate-900">
                    ¿Olvidaste tu acceso?
                  </Link>
                </div>
                <div className="relative">
                  <Lock className="pointer-events-none absolute left-3.5 top-3.5 h-4 w-4 text-slate-400" />
                  <input
                    type={showPass ? 'text' : 'password'}
                    required
                    autoComplete="current-password"
                    placeholder="Tu contraseña"
                    value={password}
                    onChange={(e) => setPassword(e.target.value)}
                    className="h-11 w-full rounded-xl border border-slate-200 bg-slate-50/50 pl-10 pr-10 text-sm text-slate-900 transition focus:border-slate-900 focus:bg-white focus:outline-none"
                  />
                  <button
                    type="button"
                    onClick={() => setShowPass((v) => !v)}
                    className="absolute right-3 top-3 text-slate-400 hover:text-slate-700"
                  >
                    {showPass ? <EyeOff className="h-4 w-4" /> : <Eye className="h-4 w-4" />}
                  </button>
                </div>
              </div>

              <button
                type="submit"
                disabled={loading}
                className="h-11 w-full rounded-xl bg-slate-900 text-sm font-bold text-white transition hover:bg-slate-800 disabled:opacity-50"
              >
                {loading ? 'Verificando credenciales...' : 'Continuar'}
              </button>
            </>
          ) : (
            <button
              type="button"
              disabled={loading}
              onClick={() => {
                if (!correo.trim() || !correo.includes('@')) {
                  setError('Escribe primero tu correo electrónico para identificar tu perfil biométrico.');
                  return;
                }
                setError(null);
                setFaceMode('login');
                setFaceModalOpen(true);
              }}
              className="flex h-11 w-full items-center justify-center gap-2 rounded-xl bg-slate-900 text-sm font-bold text-white transition hover:bg-slate-800 disabled:opacity-50"
            >
              <ScanFace className="h-4 w-4 text-emerald-400" />
              Entrar con Face ID
            </button>
          )}

          <p className="pt-2 text-center text-xs text-slate-500">
            ¿Aún no tienes cuenta?{' '}
            <Link to="/register" className="font-bold text-slate-900 hover:underline">
              Crear cuenta gratis
            </Link>
          </p>
        </form>
      ) : (
        <div className="space-y-4">
          <div>
            <label className="mb-1.5 block text-xs font-semibold text-slate-700">
              Código de 6 dígitos (Google Authenticator / Authy)
            </label>
            <div className="relative">
              <KeyRound className="pointer-events-none absolute left-3.5 top-3.5 h-4 w-4 text-slate-400" />
              <input
                type="text"
                inputMode="numeric"
                maxLength={6}
                autoFocus
                value={otp}
                onChange={(e) => setOtp(e.target.value.replace(/\D/g, ''))}
                onKeyDown={(e) => e.key === 'Enter' && otp.length === 6 && handleVerify2fa(false)}
                placeholder="000 000"
                className="h-12 w-full rounded-xl border border-slate-200 bg-slate-50/50 pl-10 pr-3 text-center font-mono text-xl font-bold tracking-[0.35em] text-slate-900 focus:border-slate-900 focus:bg-white focus:outline-none"
              />
            </div>
          </div>

          <button
            type="button"
            disabled={loading || otp.length !== 6}
            onClick={() => handleVerify2fa(false)}
            className="h-11 w-full rounded-xl bg-slate-900 text-sm font-bold text-white transition hover:bg-slate-800 disabled:opacity-40"
          >
            {loading ? 'Validando en servidor...' : 'Validar 2FA y Entrar'}
          </button>

          {challenge.webFaceIdEnabled && (
            <button
              type="button"
              onClick={() => {
                setFaceMode('2fa');
                setFaceModalOpen(true);
              }}
              className="flex h-11 w-full items-center justify-center gap-2 rounded-xl border border-slate-200 text-sm font-semibold text-slate-700 hover:bg-slate-50"
            >
              <ScanFace className="h-4 w-4 text-slate-900" />
              Confirmar segundo factor con Face ID
            </button>
          )}

          {challenge.otpauthUri && (
            <div className="rounded-2xl border border-slate-200 bg-slate-50/70 p-3">
              <button
                type="button"
                onClick={() => setShowQrSetup((v) => !v)}
                className="flex w-full items-center justify-between text-left text-xs font-semibold text-slate-700"
              >
                <span>¿Aún no vinculas Google Authenticator? Mostrar QR</span>
                {showQrSetup ? <ChevronUp className="h-4 w-4" /> : <ChevronDown className="h-4 w-4" />}
              </button>
              {showQrSetup && (
                <div className="mt-3 flex flex-col items-center gap-2 border-t border-slate-200 pt-3">
                  <QrCodeBox value={challenge.otpauthUri} size={148} />
                  <a
                    href={challenge.otpauthUri}
                    className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3 py-1.5 text-[11px] font-bold text-slate-900 hover:bg-slate-100"
                  >
                    <ExternalLink className="h-3.5 w-3.5" />
                    Vincular automáticamente en App 2FA
                  </a>
                  {challenge.totpSecret && (
                    <p className="text-[11px] text-slate-600">
                      Clave manual:{' '}
                      <span className="font-mono font-bold text-slate-900 select-all">
                        {challenge.totpSecret}
                      </span>
                    </p>
                  )}
                </div>
              )}
            </div>
          )}

          <button
            type="button"
            onClick={() => {
              setChallenge(null);
              setOtp('');
              setError(null);
            }}
            className="w-full text-center text-xs font-semibold text-slate-500 hover:text-slate-900"
          >
            Volver al inicio de sesión
          </button>
        </div>
      )}

      {conflict && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/70 p-4 backdrop-blur-sm">
          <div className="w-full max-w-md rounded-3xl border border-slate-200 bg-white p-6 shadow-2xl">
            <div className="flex items-center gap-3 text-amber-600">
              <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-amber-50">
                <AlertTriangle className="h-5 w-5" />
              </div>
              <h2 className="text-base font-extrabold text-slate-900">Sesión Activa Detectada</h2>
            </div>
            <p className="mt-3 text-sm leading-relaxed text-slate-600">{conflict.message}</p>
            <div className="mt-3 rounded-xl bg-slate-50 px-3 py-2 text-xs text-slate-700">
              Dispositivo conectado: <span className="font-bold">{conflict.activeDevice}</span>
            </div>
            <div className="mt-5 flex gap-3">
              <button
                type="button"
                onClick={() => setConflict(null)}
                className="flex-1 rounded-xl border border-slate-200 py-2.5 text-sm font-semibold text-slate-700 hover:bg-slate-50"
              >
                Cancelar
              </button>
              <button
                type="button"
                onClick={() => (conflict.viaFaceId ? forceFaceIdLogin() : handleLogin(true))}
                className="flex-1 rounded-xl bg-slate-900 py-2.5 text-sm font-bold text-white hover:bg-slate-800"
              >
                Cerrar anterior y entrar
              </button>
            </div>
          </div>
        </div>
      )}

      <FaceIdScannerModal
        open={faceModalOpen}
        correo={challenge?.correo || correo}
        title={faceMode === '2fa' ? 'Confirmar 2FA con Face ID' : 'Verificación Biométrica Facial'}
        onSuccess={handleFaceIdSuccess}
        onClose={() => setFaceModalOpen(false)}
      />
    </AuthLayout>
  );
};
