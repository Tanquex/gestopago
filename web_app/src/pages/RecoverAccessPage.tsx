import React, { useState } from 'react';
import { Link } from 'react-router-dom';
import { ArrowLeft, CheckCircle2, Eye, EyeOff, ShieldAlert } from 'lucide-react';
import { apiClient } from '../core/api/apiClient';
import { encryptWithAntiReplay, sanitizeInput } from '../core/security/inCodeCrypto';
import { RegisterResponse } from '../core/types';
import { AuthLayout } from '../components/AuthLayout';
import { QrCodeBox } from '../components/QrCodeBox';

export const RecoverAccessPage: React.FC = () => {
  const [correo, setCorreo] = useState('');
  const [curp, setCurp] = useState('');
  const [rfc, setRfc] = useState('');
  const [newPassword, setNewPassword] = useState('');
  const [confirmPassword, setConfirmPassword] = useState('');
  const [showPass, setShowPass] = useState(false);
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
      setError(axiosErr?.response?.data?.mensaje || 'No se pudo verificar tu identidad.');
    } finally {
      setLoading(false);
    }
  };

  const inputClass =
    'h-11 w-full rounded-xl border border-slate-200 bg-slate-50/50 px-3 text-sm text-slate-900 focus:border-slate-900 focus:bg-white focus:outline-none';

  return (
    <AuthLayout
      title={result ? 'Acceso restablecido' : 'Recuperar acceso y 2FA'}
      subtitle={
        result
          ? 'Escanea el nuevo código QR para actualizar tu autenticador.'
          : 'Valida tu identidad con Correo, CURP y RFC para asignar nueva contraseña y rotar tu clave 2FA.'
      }
    >
      {result ? (
        <div className="space-y-4 text-center">
          <CheckCircle2 className="mx-auto h-12 w-12 text-emerald-600" />
          <div className="flex justify-center">
            <QrCodeBox value={result.otpauthUri} size={168} />
          </div>
          {result.otpauthUri && (
            <a
              href={result.otpauthUri}
              className="inline-flex h-9 items-center justify-center rounded-xl border border-slate-200 bg-white px-4 text-xs font-bold text-slate-900 hover:bg-slate-50"
            >
              Vincular automáticamente en App 2FA
            </a>
          )}
          <p className="rounded-xl border border-slate-200 bg-slate-50 py-2 font-mono text-xs font-bold text-slate-900 select-all">
            {result.totpSecret}
          </p>
          <Link
            to="/login"
            className="flex h-11 w-full items-center justify-center rounded-xl bg-slate-900 text-sm font-bold text-white hover:bg-slate-800"
          >
            Iniciar Sesión
          </Link>
        </div>
      ) : (
        <>
          {error && (
            <div className="mb-4 flex items-start gap-2 rounded-xl border border-red-200 bg-red-50 px-3 py-2.5 text-xs text-red-800">
              <ShieldAlert className="mt-0.5 h-4 w-4 shrink-0" />
              <span>{error}</span>
            </div>
          )}

          <form onSubmit={handleSubmit} className="space-y-3.5">
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-700">Correo electrónico</label>
              <input type="email" required value={correo} onChange={(e) => setCorreo(e.target.value)} className={inputClass} />
            </div>
            <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
              <div>
                <label className="mb-1 block text-xs font-semibold text-slate-700">CURP</label>
                <input required maxLength={18} value={curp} onChange={(e) => setCurp(e.target.value.toUpperCase())} className={`${inputClass} font-mono uppercase`} />
              </div>
              <div>
                <label className="mb-1 block text-xs font-semibold text-slate-700">RFC</label>
                <input required maxLength={13} value={rfc} onChange={(e) => setRfc(e.target.value.toUpperCase())} className={`${inputClass} font-mono uppercase`} />
              </div>
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-700">Nueva contraseña</label>
              <div className="relative">
                <input
                  type={showPass ? 'text' : 'password'}
                  required
                  value={newPassword}
                  onChange={(e) => setNewPassword(e.target.value)}
                  placeholder="Mín. 8 caracteres, Aa1@"
                  className={`${inputClass} pr-10`}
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
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-700">Confirmar nueva contraseña</label>
              <input
                type={showPass ? 'text' : 'password'}
                required
                value={confirmPassword}
                onChange={(e) => setConfirmPassword(e.target.value)}
                className={inputClass}
              />
            </div>

            <button
              type="submit"
              disabled={loading}
              className="h-11 w-full rounded-xl bg-slate-900 text-sm font-bold text-white hover:bg-slate-800 disabled:opacity-50"
            >
              {loading ? 'Validando identidad...' : 'Restablecer Contraseña y 2FA'}
            </button>

            <Link
              to="/login"
              className="flex items-center justify-center gap-1 pt-1 text-xs font-semibold text-slate-500 hover:text-slate-900"
            >
              <ArrowLeft className="h-3.5 w-3.5" /> Volver al inicio de sesión
            </Link>
          </form>
        </>
      )}
    </AuthLayout>
  );
};
