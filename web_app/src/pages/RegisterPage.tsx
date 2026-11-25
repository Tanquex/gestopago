import React, { useState } from 'react';
import { Link } from 'react-router-dom';
import { ArrowLeft, ArrowRight, Check, CheckCircle2, Copy, Eye, EyeOff, ShieldCheck } from 'lucide-react';
import { apiClient } from '../core/api/apiClient';
import { sanitizeInput } from '../core/security/inCodeCrypto';
import { RegisterResponse } from '../core/types';
import { AuthLayout } from '../components/AuthLayout';
import { QrCodeBox } from '../components/QrCodeBox';

export const RegisterPage: React.FC = () => {
  const [step, setStep] = useState<1 | 2 | 3>(1);
  const [showPass, setShowPass] = useState(false);
  const [copiedKey, setCopiedKey] = useState<string | null>(null);
  const [form, setForm] = useState({
    nombre: '',
    segundoNombre: '',
    apellidoPaterno: '',
    apellidoMaterno: '',
    fechaNacimiento: '1995-05-15',
    curp: '',
    rfc: '',
    sexo: 'MASCULINO',
    estadoCivil: 'SOLTERO',
    correo: '',
    telefonoMovil: '',
    calle: '',
    numeroExterior: '',
    colonia: '',
    municipio: '',
    estado: 'Ciudad de México',
    codigoPostal: '',
    ocupacion: '',
    empresa: '',
    ingresoMensual: '25000',
    saldoInicial: '5000',
    password: '',
    confirmPassword: '',
  });
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [result, setResult] = useState<RegisterResponse | null>(null);

  const update = (key: keyof typeof form, value: string) => {
    setForm((prev) => ({ ...prev, [key]: value }));
  };

  const copyText = async (label: string, val: string) => {
    await navigator.clipboard?.writeText(val);
    setCopiedKey(label);
    setTimeout(() => setCopiedKey(null), 1600);
  };

  const validateStepAndNext = () => {
    setError(null);
    if (step === 1) {
      if (!form.nombre.trim() || !form.apellidoPaterno.trim() || !form.apellidoMaterno.trim()) {
        setError('Completa tu nombre y ambos apellidos.');
        return;
      }
      if (form.curp.trim().length !== 18 || form.rfc.trim().length < 12) {
        setError('Ingresa una CURP válida (18 caracteres) y un RFC válido (12 o 13 caracteres).');
        return;
      }
      if (form.telefonoMovil.trim().length !== 10) {
        setError('El teléfono móvil debe tener exactamente 10 dígitos.');
        return;
      }
      setStep(2);
      return;
    }
    if (step === 2) {
      if (
        !form.calle.trim() ||
        !form.numeroExterior.trim() ||
        !form.colonia.trim() ||
        !form.municipio.trim() ||
        form.codigoPostal.trim().length !== 5 ||
        !form.ocupacion.trim() ||
        !form.empresa.trim()
      ) {
        setError('Completa tu domicilio (código postal de 5 dígitos), ocupación y empresa.');
        return;
      }
      setStep(3);
    }
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    if (form.password !== form.confirmPassword) {
      setError('Las contraseñas no coinciden.');
      return;
    }

    setLoading(true);
    try {
      const payload = {
        nombre: sanitizeInput(form.nombre),
        segundoNombre: sanitizeInput(form.segundoNombre) || undefined,
        apellidoPaterno: sanitizeInput(form.apellidoPaterno),
        apellidoMaterno: sanitizeInput(form.apellidoMaterno),
        fechaNacimiento: form.fechaNacimiento,
        curp: sanitizeInput(form.curp).toUpperCase(),
        rfc: sanitizeInput(form.rfc).toUpperCase(),
        sexo: form.sexo,
        nacionalidad: 'Mexicana',
        estadoCivil: form.estadoCivil,
        correo: sanitizeInput(form.correo).toLowerCase(),
        telefonoMovil: sanitizeInput(form.telefonoMovil),
        domicilio: {
          calle: sanitizeInput(form.calle),
          numeroExterior: sanitizeInput(form.numeroExterior),
          colonia: sanitizeInput(form.colonia),
          municipio: sanitizeInput(form.municipio),
          estado: sanitizeInput(form.estado),
          codigoPostal: sanitizeInput(form.codigoPostal),
          pais: 'México',
        },
        ocupacion: sanitizeInput(form.ocupacion),
        empresa: sanitizeInput(form.empresa),
        ingresoMensual: Number(form.ingresoMensual),
        saldoInicial: Number(form.saldoInicial || 0),
        password: form.password,
      };

      const res = await apiClient.post<RegisterResponse>('/auth/register', payload);
      setResult(res.data);
    } catch (err: unknown) {
      const axiosErr = err as { response?: { data?: { mensaje?: string; errores?: Record<string, string> } } };
      const errores = axiosErr?.response?.data?.errores;
      if (errores && Object.keys(errores).length > 0) {
        setError(Object.values(errores)[0]);
      } else {
        setError(axiosErr?.response?.data?.mensaje || 'No se pudo completar el registro. Verifica tus datos.');
      }
    } finally {
      setLoading(false);
    }
  };

  if (result) {
    return (
      <AuthLayout
        title="Cuenta lista para operar"
        subtitle="Guarda tu número de cuenta y vincula tu llave 2FA en Google Authenticator."
      >
        <div className="space-y-5 text-center">
          <div className="mx-auto flex h-12 w-12 items-center justify-center rounded-2xl bg-emerald-50 text-emerald-600">
            <CheckCircle2 className="h-7 w-7" />
          </div>

          <div className="space-y-2 rounded-2xl border border-slate-200 bg-slate-50 p-4 text-left text-xs">
            <p className="font-bold text-slate-900">{result.nombreCompleto}</p>
            <p className="text-slate-600">
              Correo: <span className="font-mono font-semibold text-slate-900">{result.correo}</span>
            </p>
            <div className="flex items-center justify-between pt-1">
              <span className="text-slate-600">
                Cuenta: <span className="font-mono font-bold text-slate-900">{result.numCuenta}</span>
              </span>
              <button
                type="button"
                onClick={() => copyText('cuenta', result.numCuenta)}
                className="inline-flex items-center gap-1 rounded-lg border border-slate-200 bg-white px-2 py-1 text-[11px] font-semibold text-slate-700"
              >
                {copiedKey === 'cuenta' ? <Check className="h-3 w-3 text-emerald-600" /> : <Copy className="h-3 w-3" />}
                {copiedKey === 'cuenta' ? 'Copiado' : 'Copiar'}
              </button>
            </div>
            <p className="text-slate-600">
              Saldo inicial:{' '}
              <span className="font-bold text-emerald-700 tabular-nums">
                ${Number(result.saldoDisponible || 0).toLocaleString('es-MX')} MXN
              </span>
            </p>
          </div>

          <div className="rounded-2xl border border-slate-200 bg-white p-4">
            <p className="text-xs font-bold text-slate-900">Escanea con Google Authenticator o Authy</p>
            <div className="my-3 flex justify-center">
              <QrCodeBox value={result.otpauthUri} size={168} />
            </div>
            <div className="flex items-center justify-center gap-2 text-[11px] text-slate-600">
              <span className="font-mono font-bold text-slate-900">{result.totpSecret}</span>
              <button
                type="button"
                onClick={() => copyText('totp', result.totpSecret)}
                className="rounded-md border border-slate-200 px-2 py-0.5 text-[11px] font-semibold hover:bg-slate-50"
              >
                {copiedKey === 'totp' ? 'Copiado' : 'Copiar clave'}
              </button>
            </div>
          </div>

          <Link
            to="/login"
            className="flex h-11 w-full items-center justify-center rounded-xl bg-slate-900 text-sm font-bold text-white hover:bg-slate-800"
          >
            Ir a Iniciar Sesión
          </Link>
        </div>
      </AuthLayout>
    );
  }

  const inputClass =
    'h-10 w-full rounded-xl border border-slate-200 bg-slate-50/50 px-3 text-sm text-slate-900 transition focus:border-slate-900 focus:bg-white focus:outline-none';

  return (
    <AuthLayout
      title="Crear cuenta nueva"
      subtitle="Completa tus datos en 3 pasos rápidos para aperturar tu cuenta bancaria digital."
      maxWidthClass="max-w-xl"
    >
      <div className="mb-5 flex items-center justify-between gap-2">
        {[
          { n: 1, label: 'Identidad' },
          { n: 2, label: 'Domicilio y perfil' },
          { n: 3, label: 'Acceso' },
        ].map((item) => (
          <div key={item.n} className="flex flex-1 items-center gap-2">
            <div
              className={`flex h-6 w-6 shrink-0 items-center justify-center rounded-full text-xs font-bold ${
                step === item.n
                  ? 'bg-slate-900 text-white'
                  : step > item.n
                    ? 'bg-emerald-600 text-white'
                    : 'bg-slate-100 text-slate-500'
              }`}
            >
              {step > item.n ? <Check className="h-3.5 w-3.5" /> : item.n}
            </div>
            <span
              className={`hidden text-xs font-semibold sm:inline ${
                step >= item.n ? 'text-slate-900' : 'text-slate-400'
              }`}
            >
              {item.label}
            </span>
          </div>
        ))}
      </div>

      {error && (
        <div className="mb-4 rounded-xl border border-red-200 bg-red-50 px-3 py-2.5 text-xs font-medium text-red-800">
          {error}
        </div>
      )}

      <form onSubmit={handleSubmit} className="space-y-4">
        {step === 1 && (
          <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Nombre *</label>
              <input required value={form.nombre} onChange={(e) => update('nombre', e.target.value)} className={inputClass} />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Segundo nombre</label>
              <input value={form.segundoNombre} onChange={(e) => update('segundoNombre', e.target.value)} className={inputClass} />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Apellido paterno *</label>
              <input required value={form.apellidoPaterno} onChange={(e) => update('apellidoPaterno', e.target.value)} className={inputClass} />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Apellido materno *</label>
              <input required value={form.apellidoMaterno} onChange={(e) => update('apellidoMaterno', e.target.value)} className={inputClass} />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Fecha nacimiento (18+) *</label>
              <input type="date" required value={form.fechaNacimiento} onChange={(e) => update('fechaNacimiento', e.target.value)} className={inputClass} />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Teléfono (10 dígitos) *</label>
              <input required maxLength={10} value={form.telefonoMovil} onChange={(e) => update('telefonoMovil', e.target.value.replace(/\D/g, ''))} className={`${inputClass} font-mono`} />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">CURP (18 caracteres) *</label>
              <input required maxLength={18} value={form.curp} onChange={(e) => update('curp', e.target.value.toUpperCase())} placeholder="PEGJ950515HDFRMN02" className={`${inputClass} font-mono uppercase`} />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">RFC (12-13 caracteres) *</label>
              <input required maxLength={13} value={form.rfc} onChange={(e) => update('rfc', e.target.value.toUpperCase())} placeholder="PEGJ9505151A2" className={`${inputClass} font-mono uppercase`} />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Sexo *</label>
              <select value={form.sexo} onChange={(e) => update('sexo', e.target.value)} className={inputClass}>
                <option value="MASCULINO">MASCULINO</option>
                <option value="FEMENINO">FEMENINO</option>
              </select>
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Estado civil *</label>
              <select value={form.estadoCivil} onChange={(e) => update('estadoCivil', e.target.value)} className={inputClass}>
                <option value="SOLTERO">SOLTERO</option>
                <option value="CASADO">CASADO</option>
              </select>
            </div>
          </div>
        )}

        {step === 2 && (
          <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Calle *</label>
              <input required value={form.calle} onChange={(e) => update('calle', e.target.value)} className={inputClass} />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Número exterior *</label>
              <input required value={form.numeroExterior} onChange={(e) => update('numeroExterior', e.target.value)} className={inputClass} />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Colonia *</label>
              <input required value={form.colonia} onChange={(e) => update('colonia', e.target.value)} className={inputClass} />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Municipio / Alcaldía *</label>
              <input required value={form.municipio} onChange={(e) => update('municipio', e.target.value)} className={inputClass} />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Estado *</label>
              <input required value={form.estado} onChange={(e) => update('estado', e.target.value)} className={inputClass} />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Código Postal (5 dígitos) *</label>
              <input required maxLength={5} value={form.codigoPostal} onChange={(e) => update('codigoPostal', e.target.value.replace(/\D/g, ''))} className={`${inputClass} font-mono`} />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Ocupación *</label>
              <input required value={form.ocupacion} onChange={(e) => update('ocupacion', e.target.value)} className={inputClass} />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Empresa *</label>
              <input required value={form.empresa} onChange={(e) => update('empresa', e.target.value)} className={inputClass} />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Ingreso mensual (MXN) *</label>
              <input type="number" min="1" step="0.01" required value={form.ingresoMensual} onChange={(e) => update('ingresoMensual', e.target.value)} className={inputClass} />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Saldo apertura cuenta (MXN)</label>
              <input type="number" min="0" step="0.01" value={form.saldoInicial} onChange={(e) => update('saldoInicial', e.target.value)} className={inputClass} />
            </div>
          </div>
        )}

        {step === 3 && (
          <div className="space-y-3">
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Correo electrónico *</label>
              <input type="email" required value={form.correo} onChange={(e) => update('correo', e.target.value)} className={inputClass} />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">
                Contraseña * (mín. 8 caracteres, mayúscula, minúscula, número y símbolo)
              </label>
              <div className="relative">
                <input
                  type={showPass ? 'text' : 'password'}
                  required
                  value={form.password}
                  onChange={(e) => update('password', e.target.value)}
                  className={`${inputClass} pr-10`}
                />
                <button
                  type="button"
                  onClick={() => setShowPass((v) => !v)}
                  className="absolute right-3 top-2.5 text-slate-400 hover:text-slate-700"
                >
                  {showPass ? <EyeOff className="h-4 w-4" /> : <Eye className="h-4 w-4" />}
                </button>
              </div>
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Confirmar contraseña *</label>
              <input
                type={showPass ? 'text' : 'password'}
                required
                value={form.confirmPassword}
                onChange={(e) => update('confirmPassword', e.target.value)}
                className={inputClass}
              />
            </div>
          </div>
        )}

        <div className="flex items-center justify-between gap-3 pt-2">
          {step > 1 ? (
            <button
              type="button"
              onClick={() => {
                setError(null);
                setStep((s) => (s === 3 ? 2 : 1));
              }}
              className="flex h-11 items-center gap-1.5 rounded-xl border border-slate-200 px-4 text-sm font-semibold text-slate-700 hover:bg-slate-50"
            >
              <ArrowLeft className="h-4 w-4" /> Anterior
            </button>
          ) : (
            <Link to="/login" className="text-xs font-semibold text-slate-500 hover:text-slate-900">
              Ya tengo cuenta
            </Link>
          )}

          {step < 3 ? (
            <button
              type="button"
              onClick={validateStepAndNext}
              className="flex h-11 items-center gap-1.5 rounded-xl bg-slate-900 px-6 text-sm font-bold text-white hover:bg-slate-800"
            >
              Siguiente <ArrowRight className="h-4 w-4" />
            </button>
          ) : (
            <button
              type="submit"
              disabled={loading}
              className="flex h-11 items-center gap-2 rounded-xl bg-slate-900 px-6 text-sm font-bold text-white hover:bg-slate-800 disabled:opacity-50"
            >
              <ShieldCheck className="h-4 w-4" />
              {loading ? 'Creando cuenta...' : 'Finalizar Registro'}
            </button>
          )}
        </div>
      </form>
    </AuthLayout>
  );
};
