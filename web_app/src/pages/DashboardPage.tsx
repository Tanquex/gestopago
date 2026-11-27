import React, { useCallback, useEffect, useRef, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import {
  Check,
  CheckCircle2,
  ChevronRight,
  Clock,
  Copy,
  Eye,
  EyeOff,
  KeyRound,
  Lock,
  LogOut,
  RefreshCw,
  ScanFace,
  Search,
  Shield,
  ShieldCheck,
  ShoppingBag,
  X,
} from 'lucide-react';
import { apiClient, sessionStorageUtil } from '../core/api/apiClient';
import { encryptWithAntiReplay, sanitizeInput } from '../core/security/inCodeCrypto';
import { PaymentResult, ProductItem, UserSession } from '../core/types';
import { DigitalReceiptModal } from '../components/DigitalReceiptModal';
import { FaceIdScannerModal } from '../components/FaceIdScannerModal';

const CATEGORIES = [
  { id: null, label: 'Todos' },
  { id: 2, label: 'Telcel' },
  { id: 1, label: 'Movistar' },
  { id: 3, label: 'AT&T' },
  { id: 4, label: 'Unefon' },
  { id: 12, label: 'Virgin' },
  { id: 5, label: 'Servicios' },
  { id: 15, label: 'Agua' },
  { id: 11, label: 'Entretenimiento' },
  { id: 10, label: 'Prepago' },
  { id: 19, label: 'Internet' },
  { id: 18, label: 'Autopistas' },
  { id: 8, label: 'Financieros' },
  { id: 7, label: 'Gobierno' },
  { id: 13, label: 'Otras recargas' },
];

export const DashboardPage: React.FC = () => {
  const navigate = useNavigate();
  const [session, setSession] = useState<UserSession | null>(() =>
    sessionStorageUtil.getUser<UserSession>(),
  );
  const [tab, setTab] = useState<'catalog' | 'history' | 'security'>('catalog');
  const [hideBalance, setHideBalance] = useState(false);
  const [copiedAccount, setCopiedAccount] = useState(false);

  const [products, setProducts] = useState<ProductItem[]>([]);
  const [catPage, setCatPage] = useState(0);
  const [catTotalPages, setCatTotalPages] = useState(1);
  const [catTotalElements, setCatTotalElements] = useState(0);
  const [selectedCategory, setSelectedCategory] = useState<number | null>(null);
  const [search, setSearch] = useState('');
  const [debouncedSearch, setDebouncedSearch] = useState('');
  const [catalogLoading, setCatalogLoading] = useState(false);
  const [syncMsg, setSyncMsg] = useState<string | null>(null);
  const [syncBusy, setSyncBusy] = useState(false);

  const [history, setHistory] = useState<PaymentResult[]>([]);
  const [historyFilter, setHistoryFilter] = useState<'ALL' | 'EXITOSA' | 'RECHAZADA'>('ALL');
  const [histPage, setHistPage] = useState(0);
  const [histTotalPages, setHistTotalPages] = useState(1);
  const [historyLoading, setHistoryLoading] = useState(false);

  const [selectedProduct, setSelectedProduct] = useState<ProductItem | null>(null);
  const [detailTx, setDetailTx] = useState<PaymentResult | null>(null);
  const [successPopupTx, setSuccessPopupTx] = useState<PaymentResult | null>(null);
  const [referencia, setReferencia] = useState('');
  const [refTouched, setRefTouched] = useState(false);
  const [monto, setMonto] = useState('');
  const [otpCode, setOtpCode] = useState('');
  const [otpTouched, setOtpTouched] = useState(false);
  const [payAuthMethod, setPayAuthMethod] = useState<'otp' | 'faceid'>('otp');
  const [purchaseBusy, setPurchaseBusy] = useState(false);
  const purchaseLockRef = useRef(false);
  const [purchaseOutcome, setPurchaseOutcome] = useState<{
    type: 'success' | 'error' | 'uncertain';
    message: string;
    detail?: PaymentResult;
  } | null>(null);

  const [faceEnrollOpen, setFaceEnrollOpen] = useState(false);
  const [facePayOpen, setFacePayOpen] = useState(false);
  const [showFacePrompt, setShowFacePrompt] = useState(false);

  const hasWebFaceId = Boolean(session?.webFaceIdEnabled);

  const formatMoney = (val: number) =>
    new Intl.NumberFormat('es-MX', { style: 'currency', currency: 'MXN' }).format(val);

  useEffect(() => {
    const t = window.setTimeout(() => setDebouncedSearch(search), 300);
    return () => window.clearTimeout(t);
  }, [search]);

  const loadSessionStatus = useCallback(async () => {
    try {
      const res = await apiClient.get('/auth/session-status');
      const webEnabled = Boolean(res.data.webFaceIdEnabled);
      const mobileEnabled = Boolean(res.data.mobileBiometricEnabled);
      setSession((prev) => {
        if (!prev) return prev;
        const updated: UserSession = {
          ...prev,
          saldoDisponible: Number(res.data.saldoDisponible ?? prev.saldoDisponible),
          faceIdEnabled: Boolean(res.data.faceIdEnabled),
          webFaceIdEnabled: webEnabled,
          mobileBiometricEnabled: mobileEnabled,
        };
        sessionStorageUtil.setSession(updated.token, updated);
        return updated;
      });
      if (!webEnabled) {
        const promptKey = `gp_web_face_prompt_${res.data.sessionId || res.data.correo || 'user'}`;
        if (!window.sessionStorage.getItem(promptKey)) {
          window.sessionStorage.setItem(promptKey, '1');
          setShowFacePrompt(true);
        }
      }
    } catch {
      // Manejado por interceptor si la sesión fue revocada
    }
  }, []);

  const loadCatalog = useCallback(
    async (page = 0) => {
      setCatalogLoading(true);
      try {
        const res = await apiClient.post('/api/v1/catalogo/productos/paginado', {
          idCatTipoServicio: selectedCategory,
          buscar: sanitizeInput(debouncedSearch) || undefined,
          pagina: page,
          tamanoPagina: 12,
        });
        setProducts(res.data.content || []);
        setCatPage(res.data.number || 0);
        setCatTotalPages(Math.max(1, res.data.totalPages || 1));
        setCatTotalElements(Number(res.data.totalElements || 0));
      } finally {
        setCatalogLoading(false);
      }
    },
    [selectedCategory, debouncedSearch],
  );

  const loadHistory = useCallback(
    async (page = 0, filter: 'ALL' | 'EXITOSA' | 'RECHAZADA' = historyFilter) => {
      if (!session?.numCuenta) return;
      setHistoryLoading(true);
      try {
        const res = await apiClient.post('/pagos/consultar', {
          numCuenta: session.numCuenta,
          ...(filter !== 'ALL' ? { estatus: filter } : {}),
          pagina: page,
          tamanoPagina: 10,
          ordenarPor: 'fechaCreacion',
          direccionOrden: 'DESC',
        });
        setHistory(res.data.content || []);
        setHistPage(res.data.number || 0);
        setHistTotalPages(Math.max(1, res.data.totalPages || 1));
      } finally {
        setHistoryLoading(false);
      }
    },
    [session?.numCuenta, historyFilter],
  );

  useEffect(() => {
    loadSessionStatus();
  }, [loadSessionStatus]);

  useEffect(() => {
    loadCatalog(0);
  }, [loadCatalog]);

  useEffect(() => {
    if (tab === 'history') {
      loadHistory(0);
    }
  }, [tab, loadHistory]);

  const handleLogout = async () => {
    try {
      await apiClient.post('/auth/logout');
    } finally {
      sessionStorageUtil.clear();
      navigate('/login', { replace: true });
    }
  };

  const copyAccount = async () => {
    if (!session?.numCuenta) return;
    await navigator.clipboard?.writeText(session.numCuenta);
    setCopiedAccount(true);
    setTimeout(() => setCopiedAccount(false), 1600);
  };

  const openCheckout = (prod: ProductItem) => {
    setSelectedProduct(prod);
    setReferencia('');
    setRefTouched(false);
    setMonto(prod.tipoFront === 2 || prod.precio <= 0 ? '100.00' : String(prod.precio));
    setOtpCode('');
    setOtpTouched(false);
    setPayAuthMethod('otp');
    setPurchaseOutcome(null);
  };

  const isServicePayment = selectedProduct?.tipoFront === 2;
  const refMaxLen = isServicePayment ? 30 : 10;

  const getReferenceStatus = (rawRef: string, serviceMode: boolean) => {
    const clean = rawRef.trim();
    if (!clean) {
      return {
        valid: false,
        error: serviceMode
          ? 'Ingresa la referencia o número de recibo (6 a 30 caracteres).'
          : 'Ingresa el número telefónico de 10 dígitos.',
      };
    }
    if (!serviceMode) {
      if (!/^\d{10}$/.test(clean)) {
        return {
          valid: false,
          error: `Debe tener exactamente 10 dígitos (${clean.length}/10).`,
        };
      }
      return { valid: true, hint: '✓ Número válido (10 dígitos)' };
    }
    if (!/^[a-zA-Z0-9-]{6,30}$/.test(clean)) {
      return {
        valid: false,
        error: `La referencia debe tener entre 6 y 30 caracteres (${clean.length}/30).`,
      };
    }
    return { valid: true, hint: '✓ Referencia válida' };
  };

  const refValidation = getReferenceStatus(referencia, isServicePayment);

  const executePurchase = async (faceIdProof?: string) => {
    if (!selectedProduct || !session || purchaseLockRef.current || purchaseBusy) {
      return;
    }
    setRefTouched(true);
    const cleanRef = sanitizeInput(referencia).trim();
    const numericAmount =
      selectedProduct.tipoFront === 2 || selectedProduct.precio <= 0
        ? Number(monto)
        : selectedProduct.precio;

    if (!refValidation.valid) {
      setPurchaseOutcome({
        type: 'error',
        message: refValidation.error || 'Verifica el número o referencia de pago.',
      });
      return;
    }
    if (!Number.isFinite(numericAmount) || numericAmount <= 0) {
      setPurchaseOutcome({ type: 'error', message: 'El monto debe ser mayor a $0.00 MXN.' });
      return;
    }
    if (!faceIdProof && !/^\d{6}$/.test(otpCode.trim())) {
      setOtpTouched(true);
      setPurchaseOutcome({
        type: 'error',
        message: 'Ingresa el código 2FA de 6 dígitos (Google Authenticator) para confirmar el pago.',
      });
      return;
    }

    purchaseLockRef.current = true;
    setPurchaseBusy(true);
    setPurchaseOutcome(null);

    const randomString = `GP-${crypto.randomUUID().slice(0, 12).toUpperCase()}`;
    const bandera = selectedProduct.tipoFront === 2 ? 'CON_REFERENCIA' : 'SIN_REFERENCIA';

    try {
      const encryptedPayload = encryptWithAntiReplay({
        numCuenta: session.numCuenta,
        idServicio: selectedProduct.idServicio,
        idProducto: selectedProduct.idProducto,
        precio: numericAmount,
        telefonoReferencia: cleanRef,
        bandera,
        ...(faceIdProof ? { faceIdProof } : { codigoOtp: otpCode.trim() }),
        randomString,
      });

      const res = await apiClient.post<PaymentResult>('/pagos/transaccion', {
        numCuenta: session.numCuenta,
        idServicio: selectedProduct.idServicio,
        idProducto: selectedProduct.idProducto,
        precio: numericAmount,
        telefonoReferencia: cleanRef,
        bandera,
        randomString,
        encryptedPayload,
      });

      const tx = res.data;
      if (tx.estatus === 'EXITOSA') {
        setSession((prev) => {
          if (!prev) return prev;
          const updated = { ...prev, saldoDisponible: Number(tx.saldoRestante) };
          sessionStorageUtil.setSession(updated.token, updated);
          return updated;
        });
        loadHistory(0);
        // Cierra el panel de pago y abre ventana emergente de confirmación
        setSelectedProduct(null);
        setOtpCode('');
        setReferencia('');
        setRefTouched(false);
        setPurchaseOutcome(null);
        setSuccessPopupTx(tx);
      } else if (tx.estatus === 'EN_REVISION') {
        loadHistory(0);
        setPurchaseOutcome({
          type: 'uncertain',
          message: tx.mensajeProveedor || 'Transacción en revisión pendiente de conciliar.',
          detail: tx,
        });
      } else {
        loadHistory(0);
        setSelectedProduct(null);
        setOtpCode('');
        setReferencia('');
        setRefTouched(false);
        setPurchaseOutcome(null);
        setSuccessPopupTx(tx);
      }
    } catch (err: unknown) {
      const axiosErr = err as { code?: string; response?: { status?: number; data?: Record<string, unknown> } };
      if (axiosErr?.code === 'ECONNABORTED' || axiosErr?.response?.status === 504) {
        setPurchaseOutcome({
          type: 'uncertain',
          message: 'Tiempo de espera agotado (504). Usa conciliación confirmTx antes de reintentar.',
        });
      } else {
        setPurchaseOutcome({
          type: 'error',
          message: String(axiosErr?.response?.data?.mensaje || 'No se pudo procesar la operación.'),
        });
      }
    } finally {
      purchaseLockRef.current = false;
      setPurchaseBusy(false);
    }
  };

  const handleConfirmTx = async (idTransaccion: number) => {
    setPurchaseBusy(true);
    try {
      const res = await apiClient.post<PaymentResult>('/pagos/confirmar', { idTransaccion });
      const tx = res.data;
      loadSessionStatus();
      if (tx.estatus === 'EXITOSA' || tx.estatus === 'RECHAZADA') {
        loadHistory(0);
        setSelectedProduct(null);
        setOtpCode('');
        setReferencia('');
        setRefTouched(false);
        setPurchaseOutcome(null);
        setSuccessPopupTx(tx);
      } else {
        setPurchaseOutcome({
          type: 'error',
          message: tx.mensajeProveedor || `Resultado: ${tx.estatus}`,
          detail: tx,
        });
      }
    } finally {
      setPurchaseBusy(false);
    }
  };

  const handleEnrollFaceId = async (descriptor: string) => {
    setFaceEnrollOpen(false);
    setShowFacePrompt(false);
    const encryptedPayload = encryptWithAntiReplay({ faceIdTemplate: descriptor });
    await apiClient.post('/auth/face-id/register', { faceIdTemplate: descriptor, encryptedPayload });
    setSession((prev) => {
      if (!prev) return prev;
      const updated = { ...prev, faceIdEnabled: true, webFaceIdEnabled: true };
      sessionStorageUtil.setSession(updated.token, updated);
      return updated;
    });
    setSyncMsg('Face ID 128-D registrado y vinculado a tu perfil web.');
  };

  const handleManualSync = async () => {
    setSyncBusy(true);
    setSyncMsg(null);
    try {
      const res = await apiClient.post('/api/v1/catalogo/sincronizar');
      const count = Array.isArray(res.data) ? res.data.length : 0;
      setSyncMsg(
        count > 0
          ? `Sincronización completada: ${count} productos actualizados desde GestoPago.`
          : 'GestoPago respondió Origen Valido (límite diario o IP). Se conservan los productos existentes en MongoDB.',
      );
      loadCatalog(0);
    } catch {
      setSyncMsg('No fue posible consultar GestoPago en este momento; catálogo local conservado.');
    } finally {
      setSyncBusy(false);
    }
  };

  const navItems = [
    { id: 'catalog' as const, label: 'Catálogo', icon: ShoppingBag },
    { id: 'history' as const, label: 'Historial', icon: Clock },
    { id: 'security' as const, label: 'Seguridad', icon: Shield },
  ];

  return (
    <div className="min-h-screen bg-[#F8FAFC] lg:flex">
      {/* Sidebar Desktop Minimalista */}
      <aside className="hidden lg:flex lg:w-64 lg:flex-col lg:justify-between border-r border-slate-200 bg-white p-5">
        <div className="space-y-8">
          <div className="flex items-center gap-3 px-2">
            <div className="flex h-9 w-9 items-center justify-center rounded-xl bg-slate-900 text-white">
              <ShieldCheck className="h-5 w-5 text-emerald-400" />
            </div>
            <div>
              <p className="text-sm font-extrabold tracking-tight text-slate-900">GestoPago</p>
              <p className="text-[11px] text-slate-500">Comercio Digital</p>
            </div>
          </div>

          <nav className="space-y-1">
            {navItems.map((item) => {
              const Icon = item.icon;
              const active = tab === item.id;
              return (
                <button
                  key={item.id}
                  type="button"
                  onClick={() => setTab(item.id)}
                  className={`flex w-full items-center gap-3 rounded-xl px-3 py-2.5 text-sm font-semibold transition ${
                    active
                      ? 'bg-slate-900 text-white shadow-sm'
                      : 'text-slate-600 hover:bg-slate-100 hover:text-slate-900'
                  }`}
                >
                  <Icon className="h-4 w-4" />
                  {item.label}
                </button>
              );
            })}
          </nav>
        </div>

        <div className="space-y-3 border-t border-slate-100 pt-4">
          <div className="px-2">
            <p className="truncate text-xs font-bold text-slate-900">{session?.nombreCliente}</p>
            <p className="truncate text-[11px] text-slate-500">{session?.correo}</p>
          </div>
          <button
            type="button"
            onClick={handleLogout}
            className="flex w-full items-center gap-2 rounded-xl border border-slate-200 px-3 py-2 text-xs font-bold text-slate-700 transition hover:bg-slate-50"
          >
            <LogOut className="h-3.5 w-3.5" />
            Cerrar sesión
          </button>
        </div>
      </aside>

      {/* Contenido Principal */}
      <div className="flex-1 pb-24 lg:pb-10">
        {/* Header Móvil */}
        <header className="sticky top-0 z-20 flex items-center justify-between border-b border-slate-200/80 bg-white/90 px-4 py-3 backdrop-blur lg:hidden">
          <div className="flex items-center gap-2.5">
            <div className="flex h-8 w-8 items-center justify-center rounded-xl bg-slate-900 text-white">
              <ShieldCheck className="h-4 w-4 text-emerald-400" />
            </div>
            <div>
              <p className="text-sm font-extrabold text-slate-900">{session?.nombreCliente || 'GestoPago'}</p>
              <p className="text-[11px] font-semibold text-emerald-700 tabular-nums">
                {hideBalance ? '••••••' : formatMoney(session?.saldoDisponible || 0)}
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={handleLogout}
            className="rounded-xl border border-slate-200 p-2 text-slate-700 hover:bg-slate-100"
            aria-label="Cerrar sesión"
          >
            <LogOut className="h-4 w-4" />
          </button>
        </header>

        <main className="mx-auto max-w-5xl space-y-6 p-4 sm:p-6 lg:p-8">
          {/* Tarjeta Wallet Hero */}
          <section className="relative overflow-hidden rounded-3xl bg-[#0B1120] p-6 text-white shadow-lg sm:p-7">
            <div className="flex flex-col justify-between gap-5 sm:flex-row sm:items-end">
              <div>
                <div className="flex items-center gap-2 text-xs font-medium text-slate-400">
                  <span>Saldo disponible</span>
                  <button
                    type="button"
                    onClick={() => setHideBalance((v) => !v)}
                    className="rounded-md p-1 hover:bg-white/10 hover:text-white"
                    aria-label="Mostrar u ocultar saldo"
                  >
                    {hideBalance ? <EyeOff className="h-3.5 w-3.5" /> : <Eye className="h-3.5 w-3.5" />}
                  </button>
                </div>
                <p className="mt-1 text-3xl font-extrabold tracking-tight text-white tabular-nums sm:text-4xl">
                  {hideBalance ? '$••••••' : formatMoney(session?.saldoDisponible || 0)}
                </p>
                <div className="mt-3 flex flex-wrap items-center gap-2 text-xs text-slate-300">
                  <span className="font-mono text-slate-400">{session?.numCuenta}</span>
                  <button
                    type="button"
                    onClick={copyAccount}
                    className="inline-flex items-center gap-1 rounded-lg bg-white/10 px-2 py-0.5 text-[11px] font-semibold text-white hover:bg-white/15"
                  >
                    {copiedAccount ? <Check className="h-3 w-3 text-emerald-400" /> : <Copy className="h-3 w-3" />}
                    {copiedAccount ? 'Copiada' : 'Copiar'}
                  </button>
                </div>
              </div>

              <div className="flex flex-wrap items-center gap-2">
                <span
                  className={`inline-flex items-center gap-1.5 rounded-full px-3 py-1 text-xs font-semibold ${
                    hasWebFaceId
                      ? 'bg-emerald-500/15 text-emerald-300 ring-1 ring-emerald-500/30'
                      : 'bg-white/10 text-slate-300 ring-1 ring-white/15'
                  }`}
                >
                  <ScanFace className="h-3.5 w-3.5" />
                  {hasWebFaceId ? 'Face ID Web activo' : 'Face ID Web pendiente'}
                </span>
                {!hasWebFaceId && (
                  <button
                    type="button"
                    onClick={() => setFaceEnrollOpen(true)}
                    className="rounded-full bg-white px-3.5 py-1 text-xs font-bold text-slate-900 hover:bg-slate-100"
                  >
                    Activar Face ID
                  </button>
                )}
              </div>
            </div>
          </section>

          {tab === 'catalog' && (
            <section className="space-y-4">
              <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
                <div>
                  <h2 className="text-lg font-extrabold tracking-tight text-slate-900">
                    Servicios y Recargas
                  </h2>
                  <p className="text-xs text-slate-500">
                    {catTotalElements > 0
                      ? `${catTotalElements} productos disponibles en catálogo GestoPago`
                      : 'Selecciona una categoría o busca por marca'}
                  </p>
                </div>
                <div className="flex items-center gap-2 sm:w-80">
                  <div className="relative flex-1">
                    <Search className="pointer-events-none absolute left-3 top-2.5 h-4 w-4 text-slate-400" />
                    <input
                      type="text"
                      value={search}
                      onChange={(e) => setSearch(e.target.value)}
                      placeholder="Buscar Telcel, CFE, Telmex..."
                      className="h-10 w-full rounded-xl border border-slate-200 bg-white pl-9 pr-8 text-sm text-slate-900 focus:border-slate-900 focus:outline-none"
                    />
                    {search && (
                      <button
                        type="button"
                        onClick={() => setSearch('')}
                        className="absolute right-2.5 top-2.5 text-slate-400 hover:text-slate-700"
                      >
                        <X className="h-4 w-4" />
                      </button>
                    )}
                  </div>
                  <button
                    type="button"
                    onClick={() => loadCatalog(0)}
                    className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border border-slate-200 bg-white text-slate-700 hover:bg-slate-50"
                    title="Actualizar lista"
                  >
                    <RefreshCw className={`h-4 w-4 ${catalogLoading ? 'animate-spin' : ''}`} />
                  </button>
                </div>
              </div>

              <div className="no-scrollbar flex gap-2 overflow-x-auto pb-1">
                {CATEGORIES.map((c) => {
                  const active = selectedCategory === c.id;
                  return (
                    <button
                      key={String(c.id)}
                      type="button"
                      onClick={() => setSelectedCategory(c.id)}
                      className={`shrink-0 rounded-full px-3.5 py-1.5 text-xs font-semibold transition ${
                        active
                          ? 'bg-slate-900 text-white'
                          : 'border border-slate-200 bg-white text-slate-600 hover:bg-slate-50 hover:text-slate-900'
                      }`}
                    >
                      {c.label}
                    </button>
                  );
                })}
              </div>

              {catalogLoading ? (
                <div className="grid grid-cols-1 gap-3 sm:grid-cols-2 lg:grid-cols-3">
                  {Array.from({ length: 6 }).map((_, i) => (
                    <div
                      key={i}
                      className="h-24 animate-pulse rounded-2xl border border-slate-200 bg-white p-4"
                    >
                      <div className="flex items-center gap-3">
                        <div className="h-12 w-12 rounded-xl bg-slate-100" />
                        <div className="flex-1 space-y-2">
                          <div className="h-3.5 w-3/4 rounded bg-slate-100" />
                          <div className="h-3 w-1/2 rounded bg-slate-100" />
                        </div>
                      </div>
                    </div>
                  ))}
                </div>
              ) : products.length === 0 ? (
                <div className="rounded-3xl border border-slate-200 bg-white p-12 text-center">
                  <p className="text-sm font-semibold text-slate-700">
                    No encontramos productos para esa búsqueda.
                  </p>
                  <button
                    type="button"
                    onClick={() => {
                      setSearch('');
                      setSelectedCategory(null);
                    }}
                    className="mt-3 rounded-xl bg-slate-900 px-4 py-2 text-xs font-bold text-white"
                  >
                    Ver todo el catálogo
                  </button>
                </div>
              ) : (
                <div className="grid grid-cols-1 gap-3 sm:grid-cols-2 lg:grid-cols-3">
                  {products.map((prod) => (
                    <button
                      key={prod.idProducto}
                      type="button"
                      onClick={() => openCheckout(prod)}
                      className="group flex items-center gap-3.5 rounded-2xl border border-slate-200 bg-white p-4 text-left transition hover:border-slate-900 hover:shadow-sm"
                    >
                      <div className="flex h-12 w-12 shrink-0 items-center justify-center overflow-hidden rounded-xl bg-slate-100 text-sm font-extrabold text-slate-700">
                        {prod.logoUrl ? (
                          <img
                            src={prod.logoUrl}
                            alt={prod.servicio}
                            className="h-10 w-10 object-contain"
                            onError={(e) => {
                              (e.currentTarget as HTMLImageElement).style.display = 'none';
                            }}
                          />
                        ) : (
                          prod.servicio.slice(0, 2).toUpperCase()
                        )}
                      </div>

                      <div className="min-w-0 flex-1">
                        <p className="truncate text-sm font-bold text-slate-900">{prod.producto}</p>
                        <p className="truncate text-xs text-slate-500">
                          {prod.servicio} • {prod.categoria}
                        </p>
                        <p className="mt-1 text-xs font-extrabold tabular-nums text-emerald-700">
                          {prod.tipoFront === 2
                            ? 'Pago de recibo (importe variable)'
                            : prod.precio > 0
                              ? formatMoney(prod.precio)
                              : 'Importe variable'}
                        </p>
                      </div>

                      <ChevronRight className="h-4 w-4 shrink-0 text-slate-300 transition group-hover:text-slate-900" />
                    </button>
                  ))}
                </div>
              )}

              {catTotalPages > 1 && (
                <div className="flex items-center justify-center gap-3 pt-2">
                  <button
                    type="button"
                    disabled={catPage === 0}
                    onClick={() => loadCatalog(catPage - 1)}
                    className="rounded-xl border border-slate-200 bg-white px-3.5 py-1.5 text-xs font-semibold text-slate-700 disabled:opacity-40"
                  >
                    Anterior
                  </button>
                  <span className="text-xs font-semibold text-slate-500 tabular-nums">
                    Página {catPage + 1} de {catTotalPages}
                  </span>
                  <button
                    type="button"
                    disabled={catPage + 1 >= catTotalPages}
                    onClick={() => loadCatalog(catPage + 1)}
                    className="rounded-xl border border-slate-200 bg-white px-3.5 py-1.5 text-xs font-semibold text-slate-700 disabled:opacity-40"
                  >
                    Siguiente
                  </button>
                </div>
              )}
            </section>
          )}

          {tab === 'history' && (
            <section className="space-y-4">
              <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
                <div>
                  <h2 className="text-lg font-extrabold tracking-tight text-slate-900">
                    Historial de Operaciones
                  </h2>
                  <p className="text-xs text-slate-500">
                    Consulta pagos aceptados y rechazados; toca una operación para abrir su comprobante digital
                  </p>
                </div>
                <button
                  type="button"
                  onClick={() => loadHistory(histPage, historyFilter)}
                  className="inline-flex items-center gap-1.5 self-start rounded-xl border border-slate-200 bg-white px-3 py-1.5 text-xs font-semibold text-slate-700 hover:bg-slate-50"
                >
                  <RefreshCw className={`h-3.5 w-3.5 ${historyLoading ? 'animate-spin' : ''}`} />
                  Refrescar
                </button>
              </div>

              <div className="flex flex-wrap gap-2">
                {[
                  { id: 'ALL' as const, label: 'Todos' },
                  { id: 'EXITOSA' as const, label: 'Aceptados' },
                  { id: 'RECHAZADA' as const, label: 'Rechazados' },
                ].map((opt) => {
                  const active = historyFilter === opt.id;
                  return (
                    <button
                      key={opt.id}
                      type="button"
                      onClick={() => {
                        setHistoryFilter(opt.id);
                        loadHistory(0, opt.id);
                      }}
                      className={`rounded-full px-3.5 py-1.5 text-xs font-bold transition ${
                        active
                          ? 'bg-slate-900 text-white'
                          : 'border border-slate-200 bg-white text-slate-600 hover:bg-slate-50 hover:text-slate-900'
                      }`}
                    >
                      {opt.label}
                    </button>
                  );
                })}
              </div>

              {historyLoading ? (
                <div className="space-y-2.5">
                  {Array.from({ length: 4 }).map((_, i) => (
                    <div key={i} className="h-16 animate-pulse rounded-2xl border border-slate-200 bg-white" />
                  ))}
                </div>
              ) : history.length === 0 ? (
                <div className="rounded-3xl border border-slate-200 bg-white p-12 text-center text-sm text-slate-500">
                  No hay operaciones registradas para este filtro.
                </div>
              ) : (
                <>
                  {/* Tabla Desktop */}
                  <div className="hidden overflow-hidden rounded-2xl border border-slate-200 bg-white md:block">
                    <table className="w-full text-left text-sm">
                      <thead className="border-b border-slate-100 bg-slate-50/70 text-[11px] uppercase tracking-wider text-slate-500">
                        <tr>
                          <th className="px-4 py-3">Fecha</th>
                          <th className="px-4 py-3">Producto</th>
                          <th className="px-4 py-3">Referencia</th>
                          <th className="px-4 py-3">Folio / Auth</th>
                          <th className="px-4 py-3">Estado</th>
                          <th className="px-4 py-3 text-right">Importe</th>
                        </tr>
                      </thead>
                      <tbody className="divide-y divide-slate-100">
                        {history.map((item) => {
                          const isRej = item.estatus === 'RECHAZADA';
                          const isRev = item.estatus === 'EN_REVISION';
                          return (
                            <tr
                              key={item.idTransaccion}
                              onClick={() => setDetailTx(item)}
                              className="cursor-pointer transition hover:bg-slate-50"
                            >
                              <td className="px-4 py-3 text-xs text-slate-500">
                                {item.fechaTransaccion
                                  ? new Date(item.fechaTransaccion).toLocaleString('es-MX')
                                  : '-'}
                              </td>
                              <td className="px-4 py-3">
                                <p className="font-bold text-slate-900">{item.nombreProducto}</p>
                                <p className="text-[11px] text-slate-500">{item.nombreServicio}</p>
                              </td>
                              <td className="px-4 py-3 font-mono text-xs text-slate-600">
                                {item.telefonoReferencia}
                              </td>
                              <td className="px-4 py-3 font-mono text-xs text-slate-600">
                                <p>{item.folioProveedor || item.randomString}</p>
                                {item.autorizacionProveedor && (
                                  <p className="text-[10px] text-slate-400">Auth: {item.autorizacionProveedor}</p>
                                )}
                              </td>
                              <td className="px-4 py-3">
                                <span
                                  className={`inline-flex rounded-full px-2.5 py-0.5 text-[11px] font-bold ${
                                    isRej
                                      ? 'bg-rose-50 text-rose-700 ring-1 ring-rose-200'
                                      : isRev
                                        ? 'bg-amber-50 text-amber-700 ring-1 ring-amber-200'
                                        : 'bg-emerald-50 text-emerald-700 ring-1 ring-emerald-200'
                                  }`}
                                >
                                  {isRej ? 'Rechazado' : isRev ? 'En revisión' : 'Aceptado'}
                                </span>
                              </td>
                              <td
                                className={`px-4 py-3 text-right font-extrabold tabular-nums ${
                                  isRej ? 'text-rose-700' : isRev ? 'text-amber-700' : 'text-emerald-700'
                                }`}
                              >
                                {formatMoney(item.precio)}
                              </td>
                            </tr>
                          );
                        })}
                      </tbody>
                    </table>
                  </div>

                  {/* Cards Móvil */}
                  <div className="space-y-2.5 md:hidden">
                    {history.map((item) => {
                      const isRej = item.estatus === 'RECHAZADA';
                      const isRev = item.estatus === 'EN_REVISION';
                      return (
                        <button
                          key={item.idTransaccion}
                          type="button"
                          onClick={() => setDetailTx(item)}
                          className="flex w-full items-center justify-between gap-3 rounded-2xl border border-slate-200 bg-white p-4 text-left"
                        >
                          <div className="min-w-0 flex-1">
                            <div className="flex items-center gap-2">
                              <p className="truncate text-sm font-bold text-slate-900">
                                {item.nombreProducto}
                              </p>
                              <span
                                className={`shrink-0 rounded-full px-2 py-0.5 text-[10px] font-bold ${
                                  isRej
                                    ? 'bg-rose-50 text-rose-700'
                                    : isRev
                                      ? 'bg-amber-50 text-amber-700'
                                      : 'bg-emerald-50 text-emerald-700'
                                }`}
                              >
                                {isRej ? 'Rechazado' : isRev ? 'Revisión' : 'Aceptado'}
                              </span>
                            </div>
                            <p className="mt-0.5 font-mono text-[11px] text-slate-500">
                              Folio {item.folioProveedor || item.randomString}
                              {item.autorizacionProveedor ? ` • Auth ${item.autorizacionProveedor}` : ''}
                            </p>
                          </div>
                          <div className="text-right">
                            <p
                              className={`text-sm font-extrabold tabular-nums ${
                                isRej ? 'text-rose-700' : isRev ? 'text-amber-700' : 'text-emerald-700'
                              }`}
                            >
                              {formatMoney(item.precio)}
                            </p>
                            <p className="text-[11px] text-slate-400">
                              {item.fechaTransaccion
                                ? new Date(item.fechaTransaccion).toLocaleDateString('es-MX')
                                : ''}
                            </p>
                          </div>
                        </button>
                      );
                    })}
                  </div>
                </>
              )}

              {histTotalPages > 1 && (
                <div className="flex items-center justify-center gap-3 pt-2">
                  <button
                    type="button"
                    disabled={histPage === 0}
                    onClick={() => loadHistory(histPage - 1)}
                    className="rounded-xl border border-slate-200 bg-white px-3.5 py-1.5 text-xs font-semibold text-slate-700 disabled:opacity-40"
                  >
                    Anterior
                  </button>
                  <span className="text-xs font-semibold text-slate-500">
                    Página {histPage + 1} de {histTotalPages}
                  </span>
                  <button
                    type="button"
                    disabled={histPage + 1 >= histTotalPages}
                    onClick={() => loadHistory(histPage + 1)}
                    className="rounded-xl border border-slate-200 bg-white px-3.5 py-1.5 text-xs font-semibold text-slate-700 disabled:opacity-40"
                  >
                    Siguiente
                  </button>
                </div>
              )}
            </section>
          )}

          {tab === 'security' && (
            <section className="grid grid-cols-1 gap-4 md:grid-cols-2">
              <div className="rounded-2xl border border-slate-200 bg-white p-5 space-y-3">
                <div className="flex items-center gap-2.5">
                  <ScanFace className="h-5 w-5 text-slate-900" />
                  <h3 className="text-sm font-extrabold text-slate-900">Biometría Facial 128-D</h3>
                </div>
                <p className="text-xs leading-relaxed text-slate-500">
                  Vincula o actualiza tu descriptor facial neuronal con prueba de vida para iniciar
                  sesión y autorizar compras sin escribir contraseña.
                </p>
                <button
                  type="button"
                  onClick={() => setFaceEnrollOpen(true)}
                  className="rounded-xl bg-slate-900 px-4 py-2.5 text-xs font-bold text-white hover:bg-slate-800"
                >
                  {hasWebFaceId ? 'Actualizar Face ID' : 'Registrar Face ID ahora'}
                </button>
              </div>

              <div className="rounded-2xl border border-slate-200 bg-white p-5 space-y-3">
                <div className="flex items-center gap-2.5">
                  <Lock className="h-5 w-5 text-slate-900" />
                  <h3 className="text-sm font-extrabold text-slate-900">Sesión Única y Catálogo</h3>
                </div>
                <p className="text-xs text-slate-500">
                  ID de sesión activo:{' '}
                  <span className="font-mono font-semibold text-slate-900">
                    {session?.sessionId?.slice(0, 14) || 'N/A'}...
                  </span>
                </p>
                <button
                  type="button"
                  disabled={syncBusy}
                  onClick={handleManualSync}
                  className="inline-flex items-center gap-2 rounded-xl border border-slate-200 px-4 py-2.5 text-xs font-bold text-slate-700 hover:bg-slate-50 disabled:opacity-50"
                >
                  <RefreshCw className={`h-3.5 w-3.5 ${syncBusy ? 'animate-spin' : ''}`} />
                  {syncBusy ? 'Consultando GestoPago...' : 'Sincronizar catálogo con GestoPago'}
                </button>
                {syncMsg && (
                  <p className="rounded-xl bg-slate-50 p-2.5 text-xs text-slate-700">{syncMsg}</p>
                )}
              </div>
            </section>
          )}
        </main>
      </div>

      {/* Bottom Bar Móvil */}
      <nav className="fixed bottom-0 left-0 right-0 z-30 flex items-center justify-around border-t border-slate-200 bg-white/95 py-2 backdrop-blur lg:hidden">
        {navItems.map((item) => {
          const Icon = item.icon;
          const active = tab === item.id;
          return (
            <button
              key={item.id}
              type="button"
              onClick={() => setTab(item.id)}
              className={`flex flex-col items-center gap-0.5 px-4 py-1 text-[11px] font-bold ${
                active ? 'text-slate-900' : 'text-slate-400'
              }`}
            >
              <Icon className="h-5 w-5" />
              {item.label}
            </button>
          );
        })}
      </nav>

      {/* Modal Checkout */}
      {selectedProduct && (
        <div className="fixed inset-0 z-40 flex items-end justify-center bg-slate-950/70 p-0 backdrop-blur-sm sm:items-center sm:p-4">
          <div className="max-h-[90vh] w-full max-w-md overflow-y-auto rounded-t-3xl bg-white p-5 shadow-2xl sm:rounded-3xl sm:p-6">
            <div className="flex items-start justify-between gap-3">
              <div>
                <p className="text-xs font-bold uppercase tracking-wider text-slate-400">
                  {selectedProduct.servicio}
                </p>
                <h3 className="text-lg font-extrabold text-slate-900">{selectedProduct.producto}</h3>
              </div>
              <button
                type="button"
                onClick={() => setSelectedProduct(null)}
                className="rounded-full p-1.5 text-slate-400 hover:bg-slate-100 hover:text-slate-700"
              >
                <X className="h-5 w-5" />
              </button>
            </div>

            {selectedProduct.legend && (
              <p className="mt-2 rounded-xl bg-slate-50 p-3 text-xs leading-relaxed text-slate-600">
                {selectedProduct.legend}
              </p>
            )}

            {purchaseOutcome && (
              <div
                className={`mt-4 rounded-2xl border p-3.5 text-xs ${
                  purchaseOutcome.type === 'uncertain'
                    ? 'border-amber-200 bg-amber-50 text-amber-900'
                    : 'border-red-200 bg-red-50 text-red-900'
                }`}
              >
                <div className="flex items-center gap-2 font-bold">
                  <span>{purchaseOutcome.message}</span>
                </div>
                {purchaseOutcome.detail && (
                  <p className="mt-1 font-mono text-[11px]">
                    Folio: {purchaseOutcome.detail.folioProveedor || purchaseOutcome.detail.randomString} •
                    Auth: {purchaseOutcome.detail.autorizacionProveedor || 'N/A'}
                  </p>
                )}
                {purchaseOutcome.type === 'uncertain' && purchaseOutcome.detail?.idTransaccion && (
                  <button
                    type="button"
                    onClick={() => handleConfirmTx(purchaseOutcome.detail!.idTransaccion)}
                    className="mt-2 rounded-lg bg-amber-600 px-3 py-1.5 text-xs font-bold text-white"
                  >
                    Verificar estado real (confirmTx)
                  </button>
                )}
              </div>
            )}

            <div className="mt-4 space-y-3">
              <div>
                <div className="mb-1 flex items-center justify-between gap-2">
                  <label className="block text-xs font-semibold text-slate-700">
                    {isServicePayment
                      ? 'Referencia / número de recibo'
                      : 'Teléfono móvil (10 dígitos exactos)'}
                  </label>
                  <span className="font-mono text-[11px] font-semibold text-slate-400">
                    {referencia.length}/{refMaxLen}
                  </span>
                </div>
                <input
                  type="text"
                  maxLength={refMaxLen}
                  inputMode={isServicePayment ? 'text' : 'numeric'}
                  disabled={purchaseBusy}
                  value={referencia}
                  onBlur={() => setRefTouched(true)}
                  onChange={(e) => {
                    const nextVal = isServicePayment
                      ? e.target.value.replace(/[^a-zA-Z0-9-]/g, '').slice(0, 30)
                      : e.target.value.replace(/\D/g, '').slice(0, 10);
                    setReferencia(nextVal);
                    setRefTouched(true);
                  }}
                  placeholder={isServicePayment ? 'Ej. 987654321012' : 'Ej. 5512345678'}
                  className={`h-11 w-full rounded-xl border bg-slate-50/50 px-3 text-sm font-mono focus:bg-white focus:outline-none ${
                    !refTouched && referencia.length === 0
                      ? 'border-slate-200 focus:border-slate-900'
                      : refValidation.valid
                        ? 'border-emerald-400 focus:border-emerald-600'
                        : 'border-red-400 bg-red-50/30 focus:border-red-500'
                  }`}
                />
                {(refTouched || referencia.length > 0) && (
                  <p
                    className={`mt-1 text-[11px] font-semibold ${
                      refValidation.valid ? 'text-emerald-700' : 'text-red-600'
                    }`}
                  >
                    {refValidation.valid ? refValidation.hint : refValidation.error}
                  </p>
                )}
              </div>

              {selectedProduct.tipoFront === 2 || selectedProduct.precio <= 0 ? (
                <div>
                  <label className="mb-1 block text-xs font-semibold text-slate-700">
                    Monto a pagar (MXN)
                  </label>
                  <input
                    type="number"
                    min="1"
                    step="0.01"
                    disabled={purchaseBusy}
                    value={monto}
                    onChange={(e) => setMonto(e.target.value)}
                    className="h-11 w-full rounded-xl border border-slate-200 bg-slate-50/50 px-3 text-sm font-bold tabular-nums focus:border-slate-900 focus:bg-white focus:outline-none"
                  />
                </div>
              ) : (
                <div className="flex items-center justify-between rounded-xl bg-slate-50 px-3.5 py-2.5 text-xs">
                  <span className="font-semibold text-slate-500">Total a pagar</span>
                  <span className="text-base font-extrabold text-slate-900 tabular-nums">
                    {formatMoney(selectedProduct.precio)}
                  </span>
                </div>
              )}

              {hasWebFaceId && (
                <div className="grid grid-cols-2 gap-1.5 rounded-xl bg-slate-100 p-1">
                  <button
                    type="button"
                    onClick={() => {
                      setPayAuthMethod('otp');
                      setPurchaseOutcome(null);
                    }}
                    className={`flex h-9 items-center justify-center gap-1.5 rounded-lg text-xs font-bold transition ${
                      payAuthMethod === 'otp'
                        ? 'bg-white text-slate-900 shadow-sm'
                        : 'text-slate-500 hover:text-slate-800'
                    }`}
                  >
                    <KeyRound className="h-3.5 w-3.5" />
                    Código 2FA
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      setPayAuthMethod('faceid');
                      setPurchaseOutcome(null);
                    }}
                    className={`flex h-9 items-center justify-center gap-1.5 rounded-lg text-xs font-bold transition ${
                      payAuthMethod === 'faceid'
                        ? 'bg-white text-slate-900 shadow-sm'
                        : 'text-slate-500 hover:text-slate-800'
                    }`}
                  >
                    <ScanFace className="h-3.5 w-3.5" />
                    Face ID
                  </button>
                </div>
              )}

              {(!hasWebFaceId || payAuthMethod === 'otp') && (
                <div>
                  <label className="mb-1 block text-xs font-semibold text-slate-700">
                    Código 2FA (Google Authenticator)
                  </label>
                  <div className="relative">
                    <KeyRound className="pointer-events-none absolute left-3.5 top-3.5 h-4 w-4 text-slate-400" />
                    <input
                      type="text"
                      inputMode="numeric"
                      maxLength={6}
                      disabled={purchaseBusy}
                      value={otpCode}
                      onBlur={() => setOtpTouched(true)}
                      onChange={(e) => {
                        setOtpCode(e.target.value.replace(/\D/g, '').slice(0, 6));
                        if (purchaseOutcome?.type === 'error') setPurchaseOutcome(null);
                      }}
                      placeholder="000 000"
                      className={`h-11 w-full rounded-xl border bg-slate-50/50 pl-10 pr-3 text-center font-mono text-lg font-bold tracking-[0.35em] focus:bg-white focus:outline-none ${
                        otpTouched && !/^\d{6}$/.test(otpCode.trim())
                          ? 'border-red-400 bg-red-50/30 focus:border-red-500'
                          : 'border-slate-200 focus:border-slate-900'
                      }`}
                    />
                  </div>
                  {otpTouched && !/^\d{6}$/.test(otpCode.trim()) && (
                    <p className="mt-1 text-[11px] font-semibold text-red-600">
                      Ingresa el código de 6 dígitos de tu app 2FA para autorizar el pago.
                    </p>
                  )}
                </div>
              )}
            </div>

            <div className="mt-5 space-y-2">
              {(!hasWebFaceId || payAuthMethod === 'otp') ? (
                <button
                  type="button"
                  disabled={purchaseBusy || !refValidation.valid}
                  onClick={() => executePurchase()}
                  className="h-11 w-full rounded-xl bg-slate-900 text-sm font-bold text-white transition hover:bg-slate-800 disabled:cursor-not-allowed disabled:opacity-50"
                >
                  {purchaseBusy ? 'Procesando pago...' : 'Confirmar y Pagar'}
                </button>
              ) : (
                <button
                  type="button"
                  disabled={purchaseBusy || !refValidation.valid}
                  onClick={() => setFacePayOpen(true)}
                  className="flex h-11 w-full items-center justify-center gap-2 rounded-xl bg-slate-900 text-sm font-bold text-white transition hover:bg-slate-800 disabled:cursor-not-allowed disabled:opacity-50"
                >
                  {purchaseBusy ? (
                    <>
                      <RefreshCw className="h-4 w-4 animate-spin text-emerald-400" />
                      Procesando pago...
                    </>
                  ) : (
                    <>
                      <ScanFace className="h-4 w-4 text-emerald-400" />
                      Autorizar y Pagar con Face ID
                    </>
                  )}
                </button>
              )}
            </div>
          </div>
        </div>
      )}

      {/* Ventana Emergente de Pago Exitoso (Comprobante Digital) */}
      {successPopupTx && (
        <DigitalReceiptModal
          tx={successPopupTx}
          mode="success"
          clienteNombre={session?.nombreCliente}
          onClose={() => setSuccessPopupTx(null)}
          onViewHistory={() => {
            setSuccessPopupTx(null);
            setTab('history');
          }}
        />
      )}

      {/* Modal Detalle Recibo desde Historial */}
      {detailTx && (
        <DigitalReceiptModal
          tx={detailTx}
          mode="history"
          clienteNombre={session?.nombreCliente}
          onClose={() => setDetailTx(null)}
        />
      )}

      {showFacePrompt && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/70 p-4 backdrop-blur-sm">
          <div className="w-full max-w-md rounded-3xl border border-slate-200 bg-white p-6 shadow-2xl">
            <div className="flex items-center gap-3">
              <div className="flex h-11 w-11 items-center justify-center rounded-2xl bg-slate-900 text-emerald-400">
                <ScanFace className="h-6 w-6" />
              </div>
              <div>
                <h2 className="text-base font-extrabold text-slate-900">¿Activar Face ID en la web?</h2>
                <p className="text-xs text-slate-500">Acceso rápido sin afectar tu huella del celular</p>
              </div>
            </div>
            <p className="mt-3 text-sm leading-relaxed text-slate-600">
              Registra tu rostro en este navegador para iniciar sesión y autorizar pagos al instante.
              Tu biometría móvil se conserva independiente.
            </p>
            <div className="mt-5 flex gap-3">
              <button
                type="button"
                onClick={() => setShowFacePrompt(false)}
                className="flex-1 rounded-xl border border-slate-200 py-2.5 text-sm font-semibold text-slate-700 hover:bg-slate-50"
              >
                Ahora no
              </button>
              <button
                type="button"
                onClick={() => {
                  setShowFacePrompt(false);
                  setFaceEnrollOpen(true);
                }}
                className="flex-1 rounded-xl bg-slate-900 py-2.5 text-sm font-bold text-white hover:bg-slate-800"
              >
                Activar ahora
              </button>
            </div>
          </div>
        </div>
      )}

      <FaceIdScannerModal
        open={faceEnrollOpen}
        correo={session?.correo || ''}
        title="Registrar Face ID en tu cuenta"
        onSuccess={handleEnrollFaceId}
        onClose={() => setFaceEnrollOpen(false)}
      />

      <FaceIdScannerModal
        open={facePayOpen}
        correo={session?.correo || ''}
        title="Autorizar Compra con Face ID"
        onSuccess={(desc) => {
          setFacePayOpen(false);
          executePurchase(desc);
        }}
        onClose={() => setFacePayOpen(false)}
      />
    </div>
  );
};
