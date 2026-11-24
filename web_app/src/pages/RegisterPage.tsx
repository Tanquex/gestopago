import React, { useState } from 'react';
import { Link } from 'react-router-dom';
import { ArrowLeft, CheckCircle2, ShieldCheck, UserPlus } from 'lucide-react';
import { apiClient } from '../core/api/apiClient';
import { sanitizeInput } from '../core/security/inCodeCrypto';
import { RegisterResponse } from '../core/types';
import { QrCodeBox } from '../components/QrCodeBox';

export const RegisterPage: React.FC = () => {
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
        const firstMsg = Object.values(errores)[0];
        setError(firstMsg);
      } else {
        setError(axiosErr?.response?.data?.mensaje || 'No se pudo completar el registro. Verifica tus datos.');
      }
    } finally {
      setLoading(false);
    }
  };

  if (result) {
    return (
      <div className="flex min-h-screen items-center justify-center bg-gradient-to-br from-slate-950 via-slate-900 to-sky-900 p-4">
        <div className="w-full max-w-lg rounded-3xl bg-white p-8 text-center shadow-2xl">
          <div className="mx-auto mb-3 flex h-14 w-14 items-center justify-center rounded-2xl bg-emerald-100 text-emerald-700">
            <CheckCircle2 className="h-8 w-8" />
          </div>
          <h1 className="text-2xl font-extrabold text-slate-900">Cuenta Creada Exitosamente</h1>
          <p className="mt-1 text-sm text-slate-600">{result.nombreCompleto}</p>

          <div className="mt-5 rounded-2xl border border-slate-200 bg-slate-50 p-4 text-left text-xs space-y-1.5">
            <p><span className="font-semibold text-slate-500">Correo:</span> <span className="font-mono font-bold text-slate-900">{result.correo}</span></p>
            <p><span className="font-semibold text-slate-500">Cuenta bancaria:</span> <span className="font-mono font-bold text-sky-700">{result.numCuenta}</span></p>
            <p><span className="font-semibold text-slate-500">Saldo inicial:</span> <span className="font-bold text-emerald-700">${result.saldoDisponible?.toLocaleString('es-MX')} MXN</span></p>
          </div>

          <div className="mt-5 rounded-2xl border border-sky-200 bg-sky-50 p-4">
            <p className="text-xs font-bold text-sky-900">Escanea este QR en Google Authenticator o Authy</p>
            <div className="my-3 flex justify-center">
              <QrCodeBox value={result.otpauthUri} size={176} />
            </div>
            <p className="text-[11px] text-sky-800">
              Clave manual Base32: <span className="font-mono font-bold select-all">{result.totpSecret}</span>
            </p>
          </div>

          <Link
            to="/login"
            className="mt-6 block w-full rounded-xl bg-sky-600 py-3 text-sm font-bold text-white hover:bg-sky-700"
          >
            Ir a Iniciar Sesión
          </Link>
        </div>
      </div>
    );
  }

  return (
    <div className="min-h-screen bg-gradient-to-br from-slate-950 via-slate-900 to-sky-900 px-4 py-8">
      <div className="mx-auto w-full max-w-3xl rounded-3xl bg-white p-6 sm:p-8 shadow-2xl">
        <div className="flex items-center justify-between gap-4 border-b border-slate-100 pb-4">
          <div className="flex items-center gap-3">
            <div className="flex h-11 w-11 items-center justify-center rounded-xl bg-sky-100 text-sky-700">
              <UserPlus className="h-6 w-6" />
            </div>
            <div>
              <h1 className="text-xl font-extrabold text-slate-900">Registro de Nuevo Cliente</h1>
              <p className="text-xs text-slate-500">Onboarding digital + cuenta bancaria + 2FA único</p>
            </div>
          </div>
          <Link to="/login" className="flex items-center gap-1 text-xs font-semibold text-sky-700 hover:underline">
            <ArrowLeft className="h-4 w-4" /> Volver al login
          </Link>
        </div>

        {error && (
          <div className="mt-4 rounded-xl border border-red-200 bg-red-50 p-3 text-sm text-red-800">
            {error}
          </div>
        )}

        <form onSubmit={handleSubmit} className="mt-5 space-y-5">
          <section className="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Nombre *</label>
              <input required value={form.nombre} onChange={(e) => update('nombre', e.target.value)} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Segundo nombre</label>
              <input value={form.segundoNombre} onChange={(e) => update('segundoNombre', e.target.value)} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Apellido paterno *</label>
              <input required value={form.apellidoPaterno} onChange={(e) => update('apellidoPaterno', e.target.value)} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Apellido materno *</label>
              <input required value={form.apellidoMaterno} onChange={(e) => update('apellidoMaterno', e.target.value)} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Fecha de nacimiento (18+) *</label>
              <input type="date" required value={form.fechaNacimiento} onChange={(e) => update('fechaNacimiento', e.target.value)} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Teléfono móvil (10 dígitos) *</label>
              <input required maxLength={10} value={form.telefonoMovil} onChange={(e) => update('telefonoMovil', e.target.value.replace(/\D/g, ''))} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm font-mono" />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">CURP (18 caracteres) *</label>
              <input required maxLength={18} value={form.curp} onChange={(e) => update('curp', e.target.value.toUpperCase())} placeholder="PEGJ950515HDFRMN02" className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm font-mono uppercase" />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">RFC (12-13 caracteres) *</label>
              <input required maxLength={13} value={form.rfc} onChange={(e) => update('rfc', e.target.value.toUpperCase())} placeholder="PEGJ9505151A2" className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm font-mono uppercase" />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Sexo *</label>
              <select value={form.sexo} onChange={(e) => update('sexo', e.target.value)} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm">
                <option value="MASCULINO">MASCULINO</option>
                <option value="FEMENINO">FEMENINO</option>
              </select>
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Estado civil *</label>
              <select value={form.estadoCivil} onChange={(e) => update('estadoCivil', e.target.value)} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm">
                <option value="SOLTERO">SOLTERO</option>
                <option value="CASADO">CASADO</option>
              </select>
            </div>
          </section>

          <section className="grid grid-cols-1 gap-3 border-t border-slate-100 pt-4 sm:grid-cols-3">
            <div className="sm:col-span-2">
              <label className="mb-1 block text-xs font-semibold text-slate-600">Calle *</label>
              <input required value={form.calle} onChange={(e) => update('calle', e.target.value)} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">No. Exterior *</label>
              <input required value={form.numeroExterior} onChange={(e) => update('numeroExterior', e.target.value)} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Colonia *</label>
              <input required value={form.colonia} onChange={(e) => update('colonia', e.target.value)} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Municipio / Alcaldía *</label>
              <input required value={form.municipio} onChange={(e) => update('municipio', e.target.value)} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Código Postal (5 dígitos) *</label>
              <input required maxLength={5} value={form.codigoPostal} onChange={(e) => update('codigoPostal', e.target.value.replace(/\D/g, ''))} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm font-mono" />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Estado *</label>
              <input required value={form.estado} onChange={(e) => update('estado', e.target.value)} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Ocupación *</label>
              <input required value={form.ocupacion} onChange={(e) => update('ocupacion', e.target.value)} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Empresa *</label>
              <input required value={form.empresa} onChange={(e) => update('empresa', e.target.value)} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Ingreso mensual (MXN) *</label>
              <input type="number" step="0.01" min="1" required value={form.ingresoMensual} onChange={(e) => update('ingresoMensual', e.target.value)} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Saldo apertura cuenta (MXN)</label>
              <input type="number" step="0.01" min="0" value={form.saldoInicial} onChange={(e) => update('saldoInicial', e.target.value)} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
            </div>
          </section>

          <section className="grid grid-cols-1 gap-3 border-t border-slate-100 pt-4 sm:grid-cols-3">
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Correo electrónico *</label>
              <input type="email" required value={form.correo} onChange={(e) => update('correo', e.target.value)} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Contraseña *</label>
              <input type="password" required value={form.password} onChange={(e) => update('password', e.target.value)} placeholder="Min 8 chars, Aa1@" className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Confirmar contraseña *</label>
              <input type="password" required value={form.confirmPassword} onChange={(e) => update('confirmPassword', e.target.value)} className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm" />
            </div>
          </section>

          <button
            type="submit"
            disabled={loading}
            className="flex w-full items-center justify-center gap-2 rounded-xl bg-sky-600 py-3 text-sm font-bold text-white hover:bg-sky-700 disabled:opacity-50"
          >
            <ShieldCheck className="h-4 w-4" />
            {loading ? 'Creando cuenta y generando clave 2FA...' : 'Registrarme y Generar Cuenta'}
          </button>
        </form>
      </div>
    </div>
  );
};
