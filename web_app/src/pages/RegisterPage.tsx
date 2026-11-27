import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import {
  AlertCircle,
  ArrowLeft,
  ArrowRight,
  Check,
  CheckCircle2,
  Copy,
  Eye,
  EyeOff,
  Loader2,
  MapPin,
  ShieldCheck,
} from 'lucide-react';
import { apiClient } from '../core/api/apiClient';
import {
  CatalogoClaveNombre,
  ColoniaItem,
  registroCatalogApi,
} from '../core/api/registroCatalogApi';
import { sanitizeInput } from '../core/security/inCodeCrypto';
import {
  evaluatePasswordStrength,
  FieldValidationResult,
  validateAddressText,
  validateBirthDate,
  validateCurp,
  validateEmail,
  validateMoney,
  validatePersonName,
  validatePhone,
  validatePostalCode,
  validateRfc,
} from '../core/security/registrationValidators';
import { RegisterResponse } from '../core/types';
import { AuthLayout } from '../components/AuthLayout';
import { QrCodeBox } from '../components/QrCodeBox';
import { SearchableApiSelect } from '../components/SearchableApiSelect';

type AvailabilityState = 'idle' | 'checking' | 'available' | 'taken';

const COMMON_MX_ZIPCODES = ['06600', '03100', '06700', '44100', '64000', '72000', '20000', '77500'];

export const RegisterPage: React.FC = () => {
  const [step, setStep] = useState<1 | 2 | 3>(1);
  const [showPass, setShowPass] = useState(false);
  const [copiedKey, setCopiedKey] = useState<string | null>(null);
  const [touched, setTouched] = useState<Record<string, boolean>>({});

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
    estado: '',
    codigoPostal: '',
    ocupacion: '',
    empresa: '',
    ingresoMensual: '25000',
    saldoInicial: '5000',
    password: '',
    confirmPassword: '',
  });

  // Catálogos en vivo (INEGI, Zippopotam, ESCO, Clearbit)
  const [estadosList, setEstadosList] = useState<CatalogoClaveNombre[]>([]);
  const [selectedCveEstado, setSelectedCveEstado] = useState('');
  const [municipiosList, setMunicipiosList] = useState<CatalogoClaveNombre[]>([]);
  const [selectedCveMunicipio, setSelectedCveMunicipio] = useState('');
  const [cpColonias, setCpColonias] = useState<string[]>([]);
  const [inegiColonias, setInegiColonias] = useState<ColoniaItem[]>([]);
  const [customColoniaMode, setCustomColoniaMode] = useState(false);
  const [cpStatus, setCpStatus] = useState<'idle' | 'loading' | 'found' | 'not_found'>('idle');

  const [emailAvail, setEmailAvail] = useState<AvailabilityState>('idle');
  const [curpAvail, setCurpAvail] = useState<AvailabilityState>('idle');
  const [rfcAvail, setRfcAvail] = useState<AvailabilityState>('idle');
  const [phoneAvail, setPhoneAvail] = useState<AvailabilityState>('idle');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [result, setResult] = useState<RegisterResponse | null>(null);

  const update = (key: keyof typeof form, value: string) => {
    setForm((prev) => ({ ...prev, [key]: value }));
    setTouched((prev) => ({ ...prev, [key]: true }));
  };

  const filterLettersOnly = (val: string) =>
    val.replace(/[^a-zA-ZáéíóúÁÉÍÓÚñÑüÜ\s]/g, '');

  const markTouched = (key: keyof typeof form) => {
    setTouched((prev) => ({ ...prev, [key]: true }));
  };

  // Cargar los 32 estados reales de INEGI al abrir el registro
  useEffect(() => {
    let active = true;
    registroCatalogApi
      .fetchEstados()
      .then((list) => {
        if (active) setEstadosList(list);
      })
      .catch(() => undefined);
    return () => {
      active = false;
    };
  }, []);

  // Validaciones en tiempo real
  const nombreVal = validatePersonName(form.nombre, 'Nombre', true);
  const segundoNombreVal = validatePersonName(form.segundoNombre, 'Segundo nombre', false);
  const paternoVal = validatePersonName(form.apellidoPaterno, 'Apellido paterno', true);
  const maternoVal = validatePersonName(form.apellidoMaterno, 'Apellido materno', true);
  const birthVal = validateBirthDate(form.fechaNacimiento);
  const emailVal = validateEmail(form.correo);
  const phoneVal = validatePhone(form.telefonoMovil);
  const curpVal = validateCurp(form.curp, form.fechaNacimiento);
  const rfcVal = validateRfc(form.rfc);

  const calleVal = validateAddressText(form.calle, 'Calle', 2, 150);
  const numExtVal = validateAddressText(form.numeroExterior, 'Número exterior', 1, 20, false);
  const coloniaVal = validateAddressText(form.colonia, 'Colonia', 2, 100);
  const municipioVal = validateAddressText(form.municipio, 'Municipio / Alcaldía', 2, 100);
  const estadoVal = validateAddressText(form.estado, 'Estado', 2, 100);
  const cpVal = validatePostalCode(form.codigoPostal);
  const ocupacionVal = validateAddressText(form.ocupacion, 'Ocupación', 2, 100);
  const empresaVal = validateAddressText(form.empresa, 'Empresa', 2, 100);
  const ingresoVal = validateMoney(form.ingresoMensual, 'Ingreso mensual', 1, 10_000_000);
  const saldoVal = validateMoney(form.saldoInicial, 'Saldo inicial', 0, 1_000_000);

  const passStrength = evaluatePasswordStrength(form.password);
  const confirmMatch =
    form.confirmPassword.length > 0 && form.password === form.confirmPassword;

  // Disponibilidad en vivo: Correo
  useEffect(() => {
    if (!emailVal.valid) {
      setEmailAvail('idle');
      return;
    }
    setEmailAvail('checking');
    let cancelled = false;
    const timer = window.setTimeout(async () => {
      try {
        const res = await apiClient.get('/auth/check-availability', {
          params: { correo: form.correo.trim().toLowerCase() },
        });
        if (!cancelled) setEmailAvail(res.data.correoDisponible ? 'available' : 'taken');
      } catch {
        if (!cancelled) setEmailAvail('idle');
      }
    }, 360);
    return () => {
      cancelled = true;
      window.clearTimeout(timer);
    };
  }, [form.correo, emailVal.valid]);

  // Disponibilidad en vivo: CURP
  useEffect(() => {
    if (!curpVal.valid) {
      setCurpAvail('idle');
      return;
    }
    setCurpAvail('checking');
    let cancelled = false;
    const timer = window.setTimeout(async () => {
      try {
        const res = await apiClient.get('/auth/check-availability', {
          params: { curp: form.curp.trim().toUpperCase() },
        });
        if (!cancelled) setCurpAvail(res.data.curpDisponible ? 'available' : 'taken');
      } catch {
        if (!cancelled) setCurpAvail('idle');
      }
    }, 360);
    return () => {
      cancelled = true;
      window.clearTimeout(timer);
    };
  }, [form.curp, curpVal.valid]);

  // Disponibilidad en vivo: RFC
  useEffect(() => {
    if (!rfcVal.valid) {
      setRfcAvail('idle');
      return;
    }
    setRfcAvail('checking');
    let cancelled = false;
    const timer = window.setTimeout(async () => {
      try {
        const res = await apiClient.get('/auth/check-availability', {
          params: { rfc: form.rfc.trim().toUpperCase() },
        });
        if (!cancelled) setRfcAvail(res.data.rfcDisponible ? 'available' : 'taken');
      } catch {
        if (!cancelled) setRfcAvail('idle');
      }
    }, 360);
    return () => {
      cancelled = true;
      window.clearTimeout(timer);
    };
  }, [form.rfc, rfcVal.valid]);

  // Disponibilidad en vivo: Teléfono móvil
  useEffect(() => {
    if (!phoneVal.valid) {
      setPhoneAvail('idle');
      return;
    }
    setPhoneAvail('checking');
    let cancelled = false;
    const timer = window.setTimeout(async () => {
      try {
        const res = await apiClient.get('/auth/check-availability', {
          params: { telefonoMovil: form.telefonoMovil.trim() },
        });
        if (!cancelled) {
          if (res.data?.telefonoDisponible === false) {
            setPhoneAvail('taken');
          } else if (res.data?.telefonoDisponible === true) {
            setPhoneAvail('available');
          } else {
            setPhoneAvail('idle');
          }
        }
      } catch {
        if (!cancelled) setPhoneAvail('idle');
      }
    }, 200);
    return () => {
      cancelled = true;
      window.clearTimeout(timer);
    };
  }, [form.telefonoMovil, phoneVal.valid]);

  // Consulta automática de CP en Zippopotam + cruce con INEGI
  useEffect(() => {
    if (!cpVal.valid) {
      setCpStatus('idle');
      return;
    }
    setCpStatus('loading');
    let cancelled = false;
    const timer = window.setTimeout(async () => {
      try {
        const data = await registroCatalogApi.lookupPostalCode(form.codigoPostal.trim());
        if (cancelled) return;
        if (data.encontrado && data.estado) {
          setCpStatus('found');
          setCpColonias(data.colonias || []);
          setSelectedCveEstado(data.cveEstado || '');
          setMunicipiosList(data.municipios || []);
          setSelectedCveMunicipio(data.cveMunicipio || '');
          setCustomColoniaMode(false);
          const firstCol = (data.colonias && data.colonias[0]) || '';
          setForm((prev) => ({
            ...prev,
            estado: data.estado || prev.estado,
            municipio: data.municipio || prev.municipio,
            colonia: firstCol || prev.colonia,
          }));
          setTouched((prev) => ({
            ...prev,
            ...(data.estado ? { estado: true } : {}),
            ...(data.municipio ? { municipio: true } : {}),
            ...(firstCol ? { colonia: true } : {}),
          }));
          if (data.cveEstado && data.cveMunicipio) {
            registroCatalogApi
              .fetchColonias(data.cveEstado, data.cveMunicipio)
              .then((cols) => {
                if (!cancelled) setInegiColonias(cols);
              })
              .catch(() => undefined);
          }
        } else {
          setCpStatus('not_found');
          setCpColonias([]);
        }
      } catch {
        if (!cancelled) setCpStatus('not_found');
      }
    }, 320);
    return () => {
      cancelled = true;
      window.clearTimeout(timer);
    };
  }, [form.codigoPostal, cpVal.valid]);

  const handleEstadoSelect = async (cveEstado: string) => {
    const found = estadosList.find((e) => e.clave === cveEstado);
    setSelectedCveEstado(cveEstado);
    setSelectedCveMunicipio('');
    setInegiColonias([]);
    setMunicipiosList([]);
    update('estado', found?.nombre || '');
    setForm((prev) => ({ ...prev, municipio: '', colonia: '' }));
    if (cveEstado) {
      try {
        const muns = await registroCatalogApi.fetchMunicipios(cveEstado);
        setMunicipiosList(muns);
      } catch {
        setMunicipiosList([]);
      }
    }
  };

  const handleMunicipioSelect = async (cveMun: string) => {
    const found = municipiosList.find((m) => m.clave === cveMun);
    setSelectedCveMunicipio(cveMun);
    update('municipio', found?.nombre || '');
    if (selectedCveEstado && cveMun) {
      try {
        const cols = await registroCatalogApi.fetchColonias(selectedCveEstado, cveMun);
        setInegiColonias(cols);
        if (!form.colonia && cols.length > 0) {
          update('colonia', cols[0].nombre);
        }
      } catch {
        setInegiColonias([]);
      }
    }
  };

  const mergedColonias = useMemo(() => {
    const set = new Set<string>();
    for (const c of cpColonias) {
      if (c.trim()) set.add(c.trim());
    }
    for (const item of inegiColonias) {
      if (item.nombre.trim()) set.add(item.nombre.trim());
    }
    return Array.from(set);
  }, [cpColonias, inegiColonias]);

  const fetchOcupacionOptions = useCallback(async (q: string) => {
    const items = await registroCatalogApi.searchOcupaciones(q);
    return items.map((o) => ({ label: o.nombre, sublabel: 'ESCO' }));
  }, []);

  const fetchEmpresaOptions = useCallback(async (q: string) => {
    const items = await registroCatalogApi.searchEmpresas(q);
    return items.map((e) => ({ label: e.nombre, sublabel: e.dominio }));
  }, []);

  const handleAddCustomEmpresa = useCallback(async (nombre: string) => {
    await registroCatalogApi.addCustomEmpresa(nombre);
  }, []);

  const step1Valid =
    nombreVal.valid &&
    segundoNombreVal.valid &&
    paternoVal.valid &&
    maternoVal.valid &&
    birthVal.valid &&
    emailVal.valid &&
    phoneVal.valid &&
    curpVal.valid &&
    rfcVal.valid &&
    emailAvail !== 'taken' &&
    emailAvail !== 'checking' &&
    phoneAvail !== 'taken' &&
    phoneAvail !== 'checking' &&
    curpAvail !== 'taken' &&
    curpAvail !== 'checking' &&
    rfcAvail !== 'taken' &&
    rfcAvail !== 'checking';

  const step2Valid =
    calleVal.valid &&
    numExtVal.valid &&
    coloniaVal.valid &&
    municipioVal.valid &&
    estadoVal.valid &&
    cpVal.valid &&
    ocupacionVal.valid &&
    empresaVal.valid &&
    ingresoVal.valid &&
    saldoVal.valid;

  const step3Valid = passStrength.valid && confirmMatch;

  const copyText = async (label: string, val: string) => {
    await navigator.clipboard?.writeText(val);
    setCopiedKey(label);
    setTimeout(() => setCopiedKey(null), 1600);
  };

  const nextStep = () => {
    setError(null);
    if (step === 1) {
      setTouched((prev) => ({
        ...prev,
        nombre: true,
        segundoNombre: true,
        apellidoPaterno: true,
        apellidoMaterno: true,
        fechaNacimiento: true,
        correo: true,
        telefonoMovil: true,
        curp: true,
        rfc: true,
      }));
      if (emailAvail === 'taken') {
        setError('Este correo ya está registrado. Inicia sesión o usa otro correo para continuar.');
        return;
      }
      if (phoneAvail === 'taken') {
        setError('Este número de teléfono móvil ya está registrado en otra cuenta.');
        return;
      }
      if (curpAvail === 'taken' || rfcAvail === 'taken') {
        setError('La CURP o el RFC ingresados ya están registrados en otra cuenta.');
        return;
      }
      if (!step1Valid) {
        setError('Corrige los campos marcados en rojo antes de continuar.');
        return;
      }
      setStep(2);
      return;
    }

    if (step === 2) {
      setTouched((prev) => ({
        ...prev,
        calle: true,
        numeroExterior: true,
        colonia: true,
        municipio: true,
        estado: true,
        codigoPostal: true,
        ocupacion: true,
        empresa: true,
        ingresoMensual: true,
        saldoInicial: true,
      }));
      if (!step2Valid) {
        setError('Selecciona o completa correctamente tu domicilio, ocupación y empresa.');
        return;
      }
      setStep(3);
    }
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    if (!step1Valid || !step2Valid || !step3Valid) {
      setError('Verifica la seguridad de tu contraseña y que todos los pasos estén completos.');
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
          numeroExterior: sanitizeInput(form.numeroExterior) || undefined,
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
        setError(axiosErr?.response?.data?.mensaje || 'No se pudo completar el registro.');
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
            {result.otpauthUri && (
              <div className="mb-3">
                <a
                  href={result.otpauthUri}
                  className="inline-flex h-9 items-center justify-center rounded-xl border border-slate-200 bg-slate-50 px-4 text-xs font-bold text-slate-900 hover:bg-slate-100"
                >
                  Vincular automáticamente en App 2FA
                </a>
              </div>
            )}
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

  const fieldBorder = (
    key: keyof typeof form,
    validation: FieldValidationResult,
    avail: AvailabilityState = 'idle',
  ) => {
    const show = Boolean(touched[key]) || form[key].length > 0;
    if (!show) return 'border-slate-200 focus:border-slate-900';
    if (!validation.valid || avail === 'taken') return 'border-red-400 bg-red-50/30 focus:border-red-500';
    if (avail === 'available' || validation.valid) return 'border-emerald-400 focus:border-emerald-600';
    return 'border-slate-200 focus:border-slate-900';
  };

  const renderFieldMsg = (
    key: keyof typeof form,
    validation: FieldValidationResult,
    avail: AvailabilityState = 'idle',
    takenMsg?: string,
  ) => {
    const show = Boolean(touched[key]) || form[key].length > 0;
    if (!show) return null;
    if (!validation.valid && validation.error) {
      return (
        <p className="mt-1 flex items-center gap-1 text-[11px] font-medium text-red-600">
          <AlertCircle className="h-3 w-3 shrink-0" />
          <span>{validation.error}</span>
        </p>
      );
    }
    if (avail === 'checking') {
      return (
        <p className="mt-1 flex items-center gap-1 text-[11px] text-slate-500">
          <Loader2 className="h-3 w-3 animate-spin" />
          <span>Verificando disponibilidad...</span>
        </p>
      );
    }
    if (avail === 'taken') {
      return (
        <p className="mt-1 flex items-center gap-1 text-[11px] font-semibold text-red-600">
          <AlertCircle className="h-3 w-3 shrink-0" />
          <span>{takenMsg || 'Este dato ya está registrado.'}</span>
        </p>
      );
    }
    if (avail === 'available') {
      return (
        <p className="mt-1 flex items-center gap-1 text-[11px] font-semibold text-emerald-700">
          <CheckCircle2 className="h-3 w-3 shrink-0" />
          <span>Disponible</span>
        </p>
      );
    }
    if (validation.hint) {
      return <p className="mt-1 text-[11px] text-emerald-700">{validation.hint}</p>;
    }
    return null;
  };

  const baseInput =
    'h-10 w-full rounded-xl border bg-slate-50/50 px-3 text-sm text-slate-900 transition focus:bg-white focus:outline-none';

  return (
    <AuthLayout
      title="Crear cuenta nueva"
      subtitle="Catálogos en vivo (INEGI, Zippopotam, ESCO, Clearbit) y validación en tiempo real."
      maxWidthClass="max-w-xl"
    >
      <div className="mb-5 flex items-center justify-between gap-2">
        {[
          { n: 1, label: 'Identidad y correo' },
          { n: 2, label: 'Domicilio y perfil' },
          { n: 3, label: 'Contraseña' },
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
          <div className="grid grid-cols-1 gap-3.5 sm:grid-cols-2">
            <div>
              <div className="mb-1 flex items-center justify-between">
                <label className="text-xs font-semibold text-slate-600">Nombre * (2–52)</label>
                <span className="text-[10px] font-mono text-slate-400">{form.nombre.trim().length}/52</span>
              </div>
              <input
                required
                maxLength={52}
                value={form.nombre}
                onBlur={() => markTouched('nombre')}
                onChange={(e) => update('nombre', filterLettersOnly(e.target.value))}
                className={`${baseInput} ${fieldBorder('nombre', nombreVal)}`}
              />
              {renderFieldMsg('nombre', nombreVal)}
            </div>

            <div>
              <div className="mb-1 flex items-center justify-between">
                <label className="text-xs font-semibold text-slate-600">Segundo nombre (opcional)</label>
                <span className="text-[10px] font-mono text-slate-400">{form.segundoNombre.trim().length}/52</span>
              </div>
              <input
                maxLength={52}
                value={form.segundoNombre}
                onBlur={() => markTouched('segundoNombre')}
                onChange={(e) => update('segundoNombre', filterLettersOnly(e.target.value))}
                className={`${baseInput} ${fieldBorder('segundoNombre', segundoNombreVal)}`}
              />
              {renderFieldMsg('segundoNombre', segundoNombreVal)}
            </div>

            <div>
              <div className="mb-1 flex items-center justify-between">
                <label className="text-xs font-semibold text-slate-600">Apellido paterno * (2–52)</label>
                <span className="text-[10px] font-mono text-slate-400">{form.apellidoPaterno.trim().length}/52</span>
              </div>
              <input
                required
                maxLength={52}
                value={form.apellidoPaterno}
                onBlur={() => markTouched('apellidoPaterno')}
                onChange={(e) => update('apellidoPaterno', filterLettersOnly(e.target.value))}
                className={`${baseInput} ${fieldBorder('apellidoPaterno', paternoVal)}`}
              />
              {renderFieldMsg('apellidoPaterno', paternoVal)}
            </div>

            <div>
              <div className="mb-1 flex items-center justify-between">
                <label className="text-xs font-semibold text-slate-600">Apellido materno * (2–52)</label>
                <span className="text-[10px] font-mono text-slate-400">{form.apellidoMaterno.trim().length}/52</span>
              </div>
              <input
                required
                maxLength={52}
                value={form.apellidoMaterno}
                onBlur={() => markTouched('apellidoMaterno')}
                onChange={(e) => update('apellidoMaterno', filterLettersOnly(e.target.value))}
                className={`${baseInput} ${fieldBorder('apellidoMaterno', maternoVal)}`}
              />
              {renderFieldMsg('apellidoMaterno', maternoVal)}
            </div>

            <div className="sm:col-span-2">
              <label className="mb-1 block text-xs font-semibold text-slate-600">Correo electrónico *</label>
              <input
                type="email"
                required
                maxLength={100}
                value={form.correo}
                onBlur={() => markTouched('correo')}
                onChange={(e) => update('correo', e.target.value)}
                placeholder="nombre@correo.com"
                className={`${baseInput} ${fieldBorder('correo', emailVal, emailAvail)}`}
              />
              {renderFieldMsg(
                'correo',
                emailVal,
                emailAvail,
                'Este correo ya está registrado. Inicia sesión o usa uno distinto.',
              )}
            </div>

            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Fecha nacimiento (18–100 años) *</label>
              <input
                type="date"
                required
                value={form.fechaNacimiento}
                onBlur={() => markTouched('fechaNacimiento')}
                onChange={(e) => update('fechaNacimiento', e.target.value)}
                className={`${baseInput} ${fieldBorder('fechaNacimiento', birthVal)}`}
              />
              {renderFieldMsg('fechaNacimiento', birthVal)}
            </div>

            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Teléfono móvil (10 dígitos) *</label>
              <input
                required
                maxLength={10}
                inputMode="numeric"
                value={form.telefonoMovil}
                onBlur={() => markTouched('telefonoMovil')}
                onChange={(e) => update('telefonoMovil', e.target.value.replace(/\D/g, ''))}
                className={`${baseInput} font-mono ${fieldBorder('telefonoMovil', phoneVal, phoneAvail)}`}
              />
              {renderFieldMsg(
                'telefonoMovil',
                phoneVal,
                phoneAvail,
                'Este número de teléfono móvil ya está registrado en otra cuenta.',
              )}
            </div>

            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">CURP (18 caracteres) *</label>
              <input
                required
                maxLength={18}
                value={form.curp}
                onBlur={() => markTouched('curp')}
                onChange={(e) => update('curp', e.target.value.toUpperCase())}
                placeholder="PEGJ950515HDFRMN02"
                className={`${baseInput} font-mono uppercase ${fieldBorder('curp', curpVal, curpAvail)}`}
              />
              {renderFieldMsg('curp', curpVal, curpAvail, 'Esta CURP ya pertenece a un cliente registrado.')}
            </div>

            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">RFC (12–13 caracteres) *</label>
              <input
                required
                maxLength={13}
                value={form.rfc}
                onBlur={() => markTouched('rfc')}
                onChange={(e) => update('rfc', e.target.value.toUpperCase())}
                placeholder="PEGJ9505151A2"
                className={`${baseInput} font-mono uppercase ${fieldBorder('rfc', rfcVal, rfcAvail)}`}
              />
              {renderFieldMsg('rfc', rfcVal, rfcAvail, 'Este RFC ya se encuentra registrado.')}
            </div>

            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Sexo *</label>
              <select
                value={form.sexo}
                onChange={(e) => update('sexo', e.target.value)}
                className={`${baseInput} border-slate-200 focus:border-slate-900`}
              >
                <option value="MASCULINO">MASCULINO</option>
                <option value="FEMENINO">FEMENINO</option>
              </select>
            </div>

            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Estado civil *</label>
              <select
                value={form.estadoCivil}
                onChange={(e) => update('estadoCivil', e.target.value)}
                className={`${baseInput} border-slate-200 focus:border-slate-900`}
              >
                <option value="SOLTERO">SOLTERO</option>
                <option value="CASADO">CASADO</option>
              </select>
            </div>
          </div>
        )}

        {step === 2 && (
          <div className="grid grid-cols-1 gap-3.5 sm:grid-cols-2">
            <div className="sm:col-span-2">
              <div className="mb-1 flex items-center justify-between">
                <label className="flex items-center gap-1 text-xs font-semibold text-slate-600">
                  <MapPin className="h-3.5 w-3.5 text-slate-400" />
                  Código Postal (5 dígitos • autocompleta Estado y Colonias) *
                </label>
                {cpStatus === 'loading' && <Loader2 className="h-3.5 w-3.5 animate-spin text-slate-500" />}
              </div>
              <input
                required
                list="mx-zipcodes"
                maxLength={5}
                inputMode="numeric"
                value={form.codigoPostal}
                onBlur={() => markTouched('codigoPostal')}
                onChange={(e) => update('codigoPostal', e.target.value.replace(/\D/g, ''))}
                placeholder="Ej. 06600, 03100, 44100..."
                className={`${baseInput} font-mono ${fieldBorder('codigoPostal', cpVal)}`}
              />
              <datalist id="mx-zipcodes">
                {COMMON_MX_ZIPCODES.map((z) => (
                  <option key={z} value={z} />
                ))}
              </datalist>
              {renderFieldMsg('codigoPostal', cpVal)}
              {cpStatus === 'found' && (
                <p className="mt-1 text-[11px] font-semibold text-emerald-700">
                  ✓ Código postal encontrado ({form.municipio ? `${form.municipio}, ` : ''}{form.estado} • {mergedColonias.length} colonias)
                </p>
              )}
            </div>

            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Estado (INEGI) *</label>
              {estadosList.length > 0 ? (
                <select
                  required
                  value={selectedCveEstado}
                  onBlur={() => markTouched('estado')}
                  onChange={(e) => handleEstadoSelect(e.target.value)}
                  className={`${baseInput} ${fieldBorder('estado', estadoVal)}`}
                >
                  <option value="">Selecciona un estado...</option>
                  {estadosList.map((e) => (
                    <option key={e.clave} value={e.clave}>
                      {e.nombre}
                    </option>
                  ))}
                </select>
              ) : (
                <input
                  required
                  value={form.estado}
                  onChange={(e) => update('estado', e.target.value)}
                  className={`${baseInput} ${fieldBorder('estado', estadoVal)}`}
                />
              )}
              {renderFieldMsg('estado', estadoVal)}
            </div>

            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Municipio / Alcaldía (INEGI) *</label>
              {municipiosList.length > 0 ? (
                <select
                  required
                  value={selectedCveMunicipio}
                  onBlur={() => markTouched('municipio')}
                  onChange={(e) => handleMunicipioSelect(e.target.value)}
                  className={`${baseInput} ${fieldBorder('municipio', municipioVal)}`}
                >
                  <option value="">Selecciona municipio / alcaldía...</option>
                  {municipiosList.map((m) => (
                    <option key={m.clave} value={m.clave}>
                      {m.nombre}
                    </option>
                  ))}
                </select>
              ) : (
                <input
                  required
                  value={form.municipio}
                  onBlur={() => markTouched('municipio')}
                  onChange={(e) => update('municipio', e.target.value)}
                  placeholder="Primero ingresa CP o Estado"
                  className={`${baseInput} ${fieldBorder('municipio', municipioVal)}`}
                />
              )}
              {renderFieldMsg('municipio', municipioVal)}
            </div>

            <div className="sm:col-span-2">
              <label className="mb-1 block text-xs font-semibold text-slate-600">Colonia / Asentamiento *</label>
              {mergedColonias.length > 0 && !customColoniaMode ? (
                <select
                  required
                  value={mergedColonias.includes(form.colonia) ? form.colonia : ''}
                  onBlur={() => markTouched('colonia')}
                  onChange={(e) => {
                    if (e.target.value === '__OTHER__') {
                      setCustomColoniaMode(true);
                      update('colonia', '');
                    } else {
                      update('colonia', e.target.value);
                    }
                  }}
                  className={`${baseInput} ${fieldBorder('colonia', coloniaVal)}`}
                >
                  <option value="">Selecciona una colonia ({mergedColonias.length} reales)...</option>
                  {mergedColonias.map((c) => (
                    <option key={c} value={c}>
                      {c}
                    </option>
                  ))}
                  <option value="__OTHER__">Otra colonia (escribir manualmente)...</option>
                </select>
              ) : (
                <div className="flex gap-2">
                  <input
                    required
                    maxLength={100}
                    value={form.colonia}
                    onBlur={() => markTouched('colonia')}
                    onChange={(e) => update('colonia', e.target.value)}
                    placeholder="Selecciona CP/Municipio arriba o escribe tu colonia"
                    className={`${baseInput} ${fieldBorder('colonia', coloniaVal)}`}
                  />
                  {mergedColonias.length > 0 && (
                    <button
                      type="button"
                      onClick={() => setCustomColoniaMode(false)}
                      className="shrink-0 rounded-xl border border-slate-200 px-3 text-xs font-semibold text-slate-700 hover:bg-slate-50"
                    >
                      Lista
                    </button>
                  )}
                </div>
              )}
              {renderFieldMsg('colonia', coloniaVal)}
            </div>

            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Calle *</label>
              <input
                required
                maxLength={150}
                value={form.calle}
                onBlur={() => markTouched('calle')}
                onChange={(e) => update('calle', e.target.value)}
                className={`${baseInput} ${fieldBorder('calle', calleVal)}`}
              />
              {renderFieldMsg('calle', calleVal)}
            </div>

            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Número exterior (opcional)</label>
              <input
                maxLength={20}
                value={form.numeroExterior}
                onBlur={() => markTouched('numeroExterior')}
                onChange={(e) => update('numeroExterior', e.target.value)}
                placeholder="Ej. 222 o déjalo vacío si es S/N"
                className={`${baseInput} ${fieldBorder('numeroExterior', numExtVal)}`}
              />
              {renderFieldMsg('numeroExterior', numExtVal)}
            </div>

            <div>
              <SearchableApiSelect
                label="Ocupación (API ESCO) *"
                placeholder="Buscar ingeniero, contador..."
                value={form.ocupacion}
                borderClass={fieldBorder('ocupacion', ocupacionVal)}
                fetchOptions={fetchOcupacionOptions}
                onBlur={() => markTouched('ocupacion')}
                onChange={(v) => update('ocupacion', v)}
              />
              {renderFieldMsg('ocupacion', ocupacionVal)}
            </div>

            <div>
              <SearchableApiSelect
                label="Empresa (API + Lista comunitaria) *"
                placeholder="Buscar o agregar tu empresa..."
                value={form.empresa}
                borderClass={fieldBorder('empresa', empresaVal)}
                fetchOptions={fetchEmpresaOptions}
                allowAddCustom
                onAddCustom={handleAddCustomEmpresa}
                onBlur={() => markTouched('empresa')}
                onChange={(v) => update('empresa', v)}
              />
              {renderFieldMsg('empresa', empresaVal)}
            </div>

            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Ingreso mensual (MXN) *</label>
              <input
                type="number"
                min="1"
                step="0.01"
                required
                value={form.ingresoMensual}
                onBlur={() => markTouched('ingresoMensual')}
                onChange={(e) => update('ingresoMensual', e.target.value)}
                className={`${baseInput} ${fieldBorder('ingresoMensual', ingresoVal)}`}
              />
              {renderFieldMsg('ingresoMensual', ingresoVal)}
            </div>

            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Saldo apertura cuenta (MXN)</label>
              <input
                type="number"
                min="0"
                step="0.01"
                value={form.saldoInicial}
                onBlur={() => markTouched('saldoInicial')}
                onChange={(e) => update('saldoInicial', e.target.value)}
                className={`${baseInput} ${fieldBorder('saldoInicial', saldoVal)}`}
              />
              {renderFieldMsg('saldoInicial', saldoVal)}
            </div>
          </div>
        )}

        {step === 3 && (
          <div className="space-y-4">
            <div className="rounded-xl border border-slate-200 bg-slate-50 px-3.5 py-2.5 text-xs text-slate-600">
              Creando acceso para <span className="font-mono font-bold text-slate-900">{form.correo}</span>
            </div>

            <div>
              <div className="mb-1 flex items-center justify-between">
                <label className="text-xs font-semibold text-slate-600">Contraseña *</label>
                <span className="text-[11px] font-bold text-slate-600">{passStrength.label}</span>
              </div>
              <div className="relative">
                <input
                  type={showPass ? 'text' : 'password'}
                  required
                  maxLength={64}
                  value={form.password}
                  onBlur={() => markTouched('password')}
                  onChange={(e) => update('password', e.target.value)}
                  className={`${baseInput} pr-10 ${
                    form.password.length === 0
                      ? 'border-slate-200 focus:border-slate-900'
                      : passStrength.valid
                        ? 'border-emerald-400 focus:border-emerald-600'
                        : 'border-amber-400 focus:border-amber-600'
                  }`}
                />
                <button
                  type="button"
                  onClick={() => setShowPass((v) => !v)}
                  className="absolute right-3 top-2.5 text-slate-400 hover:text-slate-700"
                >
                  {showPass ? <EyeOff className="h-4 w-4" /> : <Eye className="h-4 w-4" />}
                </button>
              </div>

              <div className="mt-2 grid grid-cols-5 gap-1">
                {[1, 2, 3, 4, 5].map((lvl) => (
                  <div
                    key={lvl}
                    className={`h-1.5 rounded-full transition ${
                      passStrength.score >= lvl
                        ? passStrength.score >= 5
                          ? 'bg-emerald-500'
                          : passStrength.score >= 3
                            ? 'bg-amber-400'
                            : 'bg-red-400'
                        : 'bg-slate-200'
                    }`}
                  />
                ))}
              </div>

              <ul className="mt-2.5 grid grid-cols-2 gap-1 text-[11px]">
                {[
                  { ok: passStrength.rules.length, text: '8 a 64 caracteres' },
                  { ok: passStrength.rules.upper, text: '1 letra mayúscula' },
                  { ok: passStrength.rules.lower, text: '1 letra minúscula' },
                  { ok: passStrength.rules.number, text: '1 número' },
                  { ok: passStrength.rules.symbol, text: '1 símbolo (@$!%*?&._#-)' },
                ].map((r) => (
                  <li
                    key={r.text}
                    className={`flex items-center gap-1 ${
                      r.ok ? 'font-semibold text-emerald-700' : 'text-slate-400'
                    }`}
                  >
                    <Check className="h-3 w-3" />
                    <span>{r.text}</span>
                  </li>
                ))}
              </ul>
            </div>

            <div>
              <label className="mb-1 block text-xs font-semibold text-slate-600">Confirmar contraseña *</label>
              <input
                type={showPass ? 'text' : 'password'}
                required
                maxLength={64}
                value={form.confirmPassword}
                onBlur={() => markTouched('confirmPassword')}
                onChange={(e) => update('confirmPassword', e.target.value)}
                className={`${baseInput} ${
                  !form.confirmPassword
                    ? 'border-slate-200 focus:border-slate-900'
                    : confirmMatch
                      ? 'border-emerald-400 focus:border-emerald-600'
                      : 'border-red-400 bg-red-50/30 focus:border-red-500'
                }`}
              />
              {form.confirmPassword.length > 0 && !confirmMatch && (
                <p className="mt-1 flex items-center gap-1 text-[11px] font-medium text-red-600">
                  <AlertCircle className="h-3 w-3" />
                  <span>Las contraseñas aún no coinciden.</span>
                </p>
              )}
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
              onClick={nextStep}
              className="flex h-11 items-center gap-1.5 rounded-xl bg-slate-900 px-6 text-sm font-bold text-white hover:bg-slate-800 disabled:opacity-40"
            >
              Siguiente <ArrowRight className="h-4 w-4" />
            </button>
          ) : (
            <button
              type="submit"
              disabled={loading || !step3Valid}
              className="flex h-11 items-center gap-2 rounded-xl bg-slate-900 px-6 text-sm font-bold text-white hover:bg-slate-800 disabled:opacity-40"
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
