import React, { useState } from 'react';
import { Link } from 'react-router-dom';
import { ArrowLeft, CheckCircle2, KeyRound, ShieldAlert } from 'lucide-react';
import { apiClient } from '../core/api/apiClient';
import { encryptWithAntiReplay, sanitizeInput } from '../core/security/inCodeCrypto';
import { RegisterResponse } from '../core/types';
import { QrCodeBox } from '../components/QrCodeBox';

export const RecoverAccessPage: React.FC = () => {
  const [correo, setCorreo] = useState('');
  const [curp, setCurp] = useState('');
  const [rfc, setRfc] = useState('');
  const [newPassword, setNewPassword] = useState('');
  const [confirmPassword, setConfirmPassword] = useState('');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [result, setResult] = useState<RegisterResponse | null>(null);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    if (newPassword !== confirmPassword) {
      setError('Las contraseñas no coinciden.');
      return;
    }
    setLoading(true);
    try {
      const cleanEmail = sanitizeInput(correo).toLowerCase();
      const cleanCurp = sanitizeInput(curp).toUpperCase();
      const cleanRfc = sanitizeInput(rfc).toUpperCase();

      const encryptedPayload = encryptWithAntiReplay({
        correo: cleanEmail,
        curp: cleanCurp,
        rfc: cleanRfc,
        newPassword,
      });

      const res = await apiClient.post<RegisterResponse>('/auth/recover-access', {
        correo: cleanEmail,
        encryptedPayload,
      });
      setResult(res.data);
    } catch (err: unknown) {
      const axiosErr = err as { response?: { data?: { mensaje?: string } } };
      setError(axiosErr?.response?.data?.mensaje || 'No se pudo verificar tu identidad para recuperar el acceso.');
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="flex min-h-screen items-center justify-center bg-gradient-to-br from-slate-950 via-slate-900 to-sky-900 p-4">
      <div className="w-full max-w-md rounded-3xl bg-white p-8 shadow-2xl">
        <div className="mb-4 flex items-center justify-between">
          <div className="flex h-11 w-11 items-center justify-center rounded-xl bg-amber-100 text-amber-700">
            <KeyRound className="h-6 w-6" />
          </div>
          <Link to="/login" className="flex items-center gap-1 text-xs font-semibold text-sky-700 hover:underline">
            <ArrowLeft className="h-4 w-4" /> Volver al login
          </Link>
        </div>

        {result ? (
          <div className="text-center">
            <CheckCircle2 className="mx-auto h-12 w-12 text-emerald-600" />
            <h1 className="mt-2 text-xl font-extrabold text-slate-900">Acceso y 2FA Restablecidos</h1>
            <p className="mt-1 text-xs text-slate-600">
              Se rotó tu contraseña y tu clave TOTP. Escanea el nuevo QR en Google Authenticator.
            </p>
            <div className="my-4 flex justify-center">
              <QrCodeBox value={result.otpauthUri} size={170} />
            </div>
            <p className="rounded-lg bg-slate-100 p-2 font-mono text-xs font-bold text-slate-800 select-all">
              {result.totpSecret}
            </p>
            <Link
              to="/login"
              className="mt-5 block w-full rounded-xl bg-sky-600 py-3 text-sm font-bold text-white hover:bg-sky-700"
            >
              Iniciar Sesión
            </Link>
          </div>
        ) : (
          <>
            <h1 className="text-xl font-extrabold text-slate-900">Recuperar Acceso y 2FA</h1>
            <p className="mt-1 text-xs text-slate-500">
              Verifica tu identidad con Correo, CURP y RFC para restablecer contraseña y rotar tu clave TOTP.
            </p>

            {error && (
              <div className="mt-4 flex items-start gap-2 rounded-xl border border-red-200 bg-red-50 p-3 text-xs text-red-800">
                <ShieldAlert className="mt-0.5 h-4 w-4 shrink-0" />
                <span>{error}</span>
              </div>
            )}

            <form onSubmit={handleSubmit} className="mt-5 space-y-3.5">
              <div>
                <label className="mb-1 block text-xs font-semibold text-slate-600">Correo electrónico</label>
                <input type="email" required value={correo} onChange={(e) => setCorreo(e.target.value)} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
              </div>
              <div>
                <label className="mb-1 block text-xs font-semibold text-slate-600">CURP</label>
                <input required maxLength={18} value={curp} onChange={(e) => setCurp(e.target.value.toUpperCase())} className="w-full rounded-xl border border-slate-300 px-3 py-2 font-mono text-sm uppercase" />
              </div>
              <div>
                <label className="mb-1 block text-xs font-semibold text-slate-600">RFC</label>
                <input required maxLength={13} value={rfc} onChange={(e) => setRfc(e.target.value.toUpperCase())} className="w-full rounded-xl border border-slate-300 px-3 py-2 font-mono text-sm uppercase" />
              </div>
              <div>
                <label className="mb-1 block text-xs font-semibold text-slate-600">Nueva contraseña</label>
                <input type="password" required value={newPassword} onChange={(e) => setNewPassword(e.target.value)} placeholder="Min 8 chars, Aa1@" className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
              </div>
              <div>
                <label className="mb-1 block text-xs font-semibold text-slate-600">Confirmar nueva contraseña</label>
                <input type="password" required value={confirmPassword} onChange={(e) => setConfirmPassword(e.target.value)} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
              </div>

              <button
                type="submit"
                disabled={loading}
                className="w-full rounded-xl bg-sky-600 py-3 text-sm font-bold text-white hover:bg-sky-700 disabled:opacity-50"
              >
                {loading ? 'Validando identidad cifrada...' : 'Restablecer Contraseña y 2FA'}
              </button>
            </form>
          </>
        )}
      </div>
    </div>
  );
};
