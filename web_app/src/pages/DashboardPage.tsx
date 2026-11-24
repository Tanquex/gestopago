import React, { useCallback, useEffect, useRef, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import {
  CheckCircle2,
  Clock,
  CreditCard,
  LogOut,
  RefreshCw,
  ScanFace,
  Search,
  ShoppingBag,
} from 'lucide-react';
import { apiClient, sessionStorageUtil } from '../core/api/apiClient';
import { encryptWithAntiReplay, sanitizeInput } from '../core/security/inCodeCrypto';
import { PaymentResult, ProductItem, UserSession } from '../core/types';
import { FaceIdScannerModal } from '../components/FaceIdScannerModal';

const CATEGORIES = [
  { id: null, label: 'Todos' },
  { id: 2, label: 'Telcel' },
  { id: 1, label: 'Movistar' },
  { id: 3, label: 'AT&T' },
  { id: 5, label: 'Servicios' },
  { id: 10, label: 'Prepago' },
  { id: 11, label: 'Entretenimiento' },
];

export const DashboardPage: React.FC = () => {
  const navigate = useNavigate();
  const [session, setSession] = useState<UserSession | null>(() =>
    sessionStorageUtil.getUser<UserSession>(),
  );
  const [tab, setTab] = useState<'catalog' | 'history'>('catalog');

  const [products, setProducts] = useState<ProductItem[]>([]);
  const [catPage, setCatPage] = useState(0);
  const [catTotalPages, setCatTotalPages] = useState(1);
  const [selectedCategory, setSelectedCategory] = useState<number | null>(null);
  const [search, setSearch] = useState('');
  const [catalogLoading, setCatalogLoading] = useState(false);

  const [history, setHistory] = useState<PaymentResult[]>([]);
  const [histPage, setHistPage] = useState(0);
  const [histTotalPages, setHistTotalPages] = useState(1);
  const [historyLoading, setHistoryLoading] = useState(false);

  const [selectedProduct, setSelectedProduct] = useState<ProductItem | null>(null);
  const [detailTx, setDetailTx] = useState<PaymentResult | null>(null);
  const [referencia, setReferencia] = useState('');
  const [pin, setPin] = useState('');
  const [purchaseBusy, setPurchaseBusy] = useState(false);
  const purchaseLockRef = useRef(false);
  const [purchaseOutcome, setPurchaseOutcome] = useState<{
    type: 'success' | 'error' | 'uncertain';
    message: string;
    detail?: PaymentResult;
  } | null>(null);

  const [faceEnrollOpen, setFaceEnrollOpen] = useState(false);
  const [facePayOpen, setFacePayOpen] = useState(false);

  const formatMoney = (val: number) =>
    new Intl.NumberFormat('es-MX', { style: 'currency', currency: 'MXN' }).format(val);

  const loadSessionStatus = useCallback(async () => {
    try {
      const res = await apiClient.get('/auth/session-status');
      setSession((prev) => {
        if (!prev) return prev;
        const updated: UserSession = {
          ...prev,
          saldoDisponible: Number(res.data.saldoDisponible ?? prev.saldoDisponible),
          faceIdEnabled: Boolean(res.data.faceIdEnabled),
        };
        sessionStorageUtil.setSession(updated.token, updated);
        return updated;
      });
    } catch {
      // Manejado por el interceptor en caso de 401 SESSION_REVOKED
    }
  }, []);

  const loadCatalog = useCallback(
    async (page = 0) => {
      setCatalogLoading(true);
      try {
        const res = await apiClient.post('/api/v1/catalogo/productos/paginado', {
          idCatTipoServicio: selectedCategory,
          buscar: sanitizeInput(search) || undefined,
          pagina: page,
          tamanoPagina: 12,
        });
        setProducts(res.data.content || []);
        setCatPage(res.data.number || 0);
        setCatTotalPages(Math.max(1, res.data.totalPages || 1));
      } finally {
        setCatalogLoading(false);
      }
    },
    [selectedCategory, search],
  );

  const loadHistory = useCallback(
    async (page = 0) => {
      if (!session?.numCuenta) return;
      setHistoryLoading(true);
      try {
        const res = await apiClient.post('/pagos/consultar', {
          numCuenta: session.numCuenta,
          estatus: 'EXITOSA',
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
    [session?.numCuenta],
  );

  useEffect(() => {
    loadSessionStatus();
    loadCatalog(0);
  }, [loadSessionStatus, loadCatalog]);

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

  const executePurchase = async (faceIdProof?: string) => {
    if (!selectedProduct || !session || purchaseLockRef.current || purchaseBusy) {
      return;
    }
    purchaseLockRef.current = true;
    setPurchaseBusy(true);
    setPurchaseOutcome(null);

    const randomString = `GP-${crypto.randomUUID().slice(0, 12).toUpperCase()}`;
    const bandera = selectedProduct.tipoFront === 2 ? 'CON_REFERENCIA' : 'SIN_REFERENCIA';
    const cleanRef = sanitizeInput(referencia);
    const precio = selectedProduct.precio > 0 ? selectedProduct.precio : 100;

    try {
      const encryptedPayload = encryptWithAntiReplay({
        numCuenta: session.numCuenta,
        idServicio: selectedProduct.idServicio,
        idProducto: selectedProduct.idProducto,
        precio,
        telefonoReferencia: cleanRef,
        bandera,
        ...(faceIdProof ? { faceIdProof } : { pin }),
        randomString,
      });

      const res = await apiClient.post<PaymentResult>('/pagos/transaccion', {
        numCuenta: session.numCuenta,
        idServicio: selectedProduct.idServicio,
        idProducto: selectedProduct.idProducto,
        precio,
        telefonoReferencia: cleanRef,
        bandera,
        randomString,
        encryptedPayload,
      });

      const tx = res.data;
      if (tx.estatus === 'EXITOSA') {
        setPurchaseOutcome({
          type: 'success',
          message: 'Compra procesada y confirmada por GestoPago.',
          detail: tx,
        });
        setSession((prev) => {
          if (!prev) return prev;
          const updated = { ...prev, saldoDisponible: Number(tx.saldoRestante) };
          sessionStorageUtil.setSession(updated.token, updated);
          return updated;
        });
        loadHistory(0);
      } else if (tx.estatus === 'EN_REVISION') {
        setPurchaseOutcome({
          type: 'uncertain',
          message: tx.mensajeProveedor || 'Transacción en revisión pendiente de conciliar.',
          detail: tx,
        });
      } else {
        setPurchaseOutcome({
          type: 'error',
          message: tx.mensajeProveedor || 'Operación rechazada por el proveedor.',
        });
      }
    } catch (err: unknown) {
      const axiosErr = err as { code?: string; response?: { status?: number; data?: Record<string, unknown> } };
      if (axiosErr?.code === 'ECONNABORTED' || axiosErr?.response?.status === 504) {
        setPurchaseOutcome({
          type: 'uncertain',
          message:
            'Tiempo de espera agotado (504). No se reintentará el cobro sin conciliar primero el estado real.',
        });
      } else {
        setPurchaseOutcome({
          type: 'error',
          message: String(axiosErr?.response?.data?.mensaje || 'Error al procesar la compra.'),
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
      setPurchaseOutcome({
        type: tx.estatus === 'EXITOSA' ? 'success' : 'error',
        message: tx.mensajeProveedor || `Resultado de conciliación: ${tx.estatus}`,
        detail: tx,
      });
      loadSessionStatus();
    } finally {
      setPurchaseBusy(false);
    }
  };

  const handleEnrollFaceId = async (descriptor: string) => {
    setFaceEnrollOpen(false);
    const encryptedPayload = encryptWithAntiReplay({ faceIdTemplate: descriptor });
    await apiClient.post('/auth/face-id/register', { faceIdTemplate: descriptor, encryptedPayload });
    setSession((prev) => {
      if (!prev) return prev;
      const updated = { ...prev, faceIdEnabled: true };
      sessionStorageUtil.setSession(updated.token, updated);
      return updated;
    });
  };

  return (
    <div className="min-h-screen bg-slate-50">
      <header className="sticky top-0 z-30 border-b border-slate-200 bg-white/95 backdrop-blur">
        <div className="mx-auto flex max-w-6xl flex-wrap items-center justify-between gap-4 px-4 py-3">
          <div>
            <h1 className="text-lg font-extrabold text-slate-900">
              {session?.nombreCliente || 'Portal GestoPago'}
            </h1>
            <p className="text-xs text-slate-500">
              Cuenta: <span className="font-mono">{session?.numCuenta}</span> • Saldo:{' '}
              <span className="font-bold text-sky-700">
                {formatMoney(session?.saldoDisponible || 0)}
              </span>
            </p>
          </div>

          <div className="flex flex-wrap items-center gap-2">
            <button
              type="button"
              onClick={() => setTab('catalog')}
              className={`flex items-center gap-1.5 rounded-xl px-3.5 py-2 text-sm font-semibold ${
                tab === 'catalog'
                  ? 'bg-sky-600 text-white'
                  : 'bg-slate-100 text-slate-700 hover:bg-slate-200'
              }`}
            >
              <ShoppingBag className="h-4 w-4" />
              Catálogo
            </button>
            <button
              type="button"
              onClick={() => setTab('history')}
              className={`flex items-center gap-1.5 rounded-xl px-3.5 py-2 text-sm font-semibold ${
                tab === 'history'
                  ? 'bg-sky-600 text-white'
                  : 'bg-slate-100 text-slate-700 hover:bg-slate-200'
              }`}
            >
              <Clock className="h-4 w-4" />
              Historial
            </button>
            {!session?.faceIdEnabled && (
              <button
                type="button"
                onClick={() => setFaceEnrollOpen(true)}
                className="flex items-center gap-1.5 rounded-xl border border-sky-200 bg-sky-50 px-3 py-2 text-sm font-semibold text-sky-700 hover:bg-sky-100"
              >
                <ScanFace className="h-4 w-4" />
                Activar Face ID
              </button>
            )}
            <button
              type="button"
              onClick={handleLogout}
              className="flex items-center gap-1.5 rounded-xl bg-slate-900 px-3.5 py-2 text-sm font-semibold text-white hover:bg-slate-800"
            >
              <LogOut className="h-4 w-4" />
              Salir
            </button>
          </div>
        </div>
      </header>

      <main className="mx-auto max-w-6xl p-4 sm:p-6">
        {tab === 'catalog' ? (
          <div className="space-y-5">
            <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
              <div className="relative flex-1">
                <Search className="absolute left-3.5 top-3 h-4 w-4 text-slate-400" />
                <input
                  type="text"
                  value={search}
                  onChange={(e) => setSearch(e.target.value)}
                  onKeyDown={(e) => e.key === 'Enter' && loadCatalog(0)}
                  placeholder="Buscar servicio o producto (Telcel, CFE, Netflix...)"
                  className="w-full rounded-xl border border-slate-300 bg-white py-2.5 pl-10 pr-4 text-sm focus:border-sky-600 focus:outline-none"
                />
              </div>
              <button
                type="button"
                onClick={() => loadCatalog(0)}
                className="flex items-center justify-center gap-2 rounded-xl bg-sky-600 px-4 py-2.5 text-sm font-semibold text-white hover:bg-sky-700"
              >
                <RefreshCw className="h-4 w-4" />
                Actualizar
              </button>
            </div>

            <div className="flex gap-2 overflow-x-auto pb-2">
              {CATEGORIES.map((c) => (
                <button
                  key={String(c.id)}
                  type="button"
                  onClick={() => setSelectedCategory(c.id)}
                  className={`shrink-0 rounded-full px-4 py-1.5 text-xs font-bold transition ${
                    selectedCategory === c.id
                      ? 'bg-slate-900 text-white'
                      : 'bg-white text-slate-700 border border-slate-200 hover:bg-slate-100'
                  }`}
                >
                  {c.label}
                </button>
              ))}
            </div>

            {catalogLoading ? (
              <div className="py-16 text-center text-sm text-slate-500">Cargando catálogo...</div>
            ) : products.length === 0 ? (
              <div className="rounded-2xl bg-white p-12 text-center text-sm text-slate-500 shadow-sm">
                No se encontraron productos disponibles.
              </div>
            ) : (
              <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-3">
                {products.map((prod) => (
                  <button
                    key={prod.idProducto}
                    type="button"
                    onClick={() => {
                      setSelectedProduct(prod);
                      setReferencia(prod.idCatTipoServicio === 10 || prod.idCatTipoServicio === 11 ? '5512345678' : '');
                      setPurchaseOutcome(null);
                    }}
                    className="flex items-center gap-4 rounded-2xl border border-slate-200 bg-white p-4 text-left shadow-sm transition hover:border-sky-400 hover:shadow-md"
                  >
                    <div className="flex h-14 w-14 shrink-0 items-center justify-center overflow-hidden rounded-xl bg-slate-100">
                      {prod.logoUrl ? (
                        <img
                          src={prod.logoUrl}
                          alt={prod.servicio}
                          className="h-12 w-12 object-contain"
                          onError={(e) => {
                            (e.currentTarget as HTMLImageElement).style.display = 'none';
                          }}
                        />
                      ) : (
                        <CreditCard className="h-6 w-6 text-sky-600" />
                      )}
                    </div>
                    <div className="min-w-0 flex-1">
                      <p className="truncate font-bold text-slate-900">{prod.producto}</p>
                      <p className="truncate text-xs text-slate-500">
                        {prod.servicio} • {prod.categoria}
                      </p>
                      <p className="mt-1 text-sm font-extrabold text-sky-700">
                        {prod.precio > 0 ? formatMoney(prod.precio) : 'Importe variable'}
                      </p>
                    </div>
                  </button>
                ))}
              </div>
            )}

            {catTotalPages > 1 && (
              <div className="flex items-center justify-center gap-4 pt-2">
                <button
                  type="button"
                  disabled={catPage === 0}
                  onClick={() => loadCatalog(catPage - 1)}
                  className="rounded-lg border px-3 py-1 text-sm disabled:opacity-40"
                >
                  Anterior
                </button>
                <span className="text-xs font-semibold text-slate-600">
                  Página {catPage + 1} de {catTotalPages}
                </span>
                <button
                  type="button"
                  disabled={catPage + 1 >= catTotalPages}
                  onClick={() => loadCatalog(catPage + 1)}
                  className="rounded-lg border px-3 py-1 text-sm disabled:opacity-40"
                >
                  Siguiente
                </button>
              </div>
            )}
          </div>
        ) : (
          <div className="space-y-4">
            <div className="flex items-center justify-between">
              <h2 className="text-lg font-bold text-slate-900">Historial de Compras Exitosas</h2>
              <button
                type="button"
                onClick={() => loadHistory(histPage)}
                className="flex items-center gap-1.5 rounded-xl border bg-white px-3 py-1.5 text-xs font-semibold text-slate-700"
              >
                <RefreshCw className="h-3.5 w-3.5" />
                Refrescar
              </button>
            </div>

            {historyLoading ? (
              <div className="py-16 text-center text-sm text-slate-500">Cargando historial...</div>
            ) : history.length === 0 ? (
              <div className="rounded-2xl bg-white p-12 text-center text-sm text-slate-500 shadow-sm">
                Aún no hay compras exitosas registradas para esta cuenta.
              </div>
            ) : (
              <div className="overflow-x-auto rounded-2xl border border-slate-200 bg-white shadow-sm">
                <table className="w-full text-left text-sm">
                  <thead className="bg-slate-50 text-xs uppercase text-slate-500">
                    <tr>
                      <th className="px-4 py-3">Fecha</th>
                      <th className="px-4 py-3">Producto</th>
                      <th className="px-4 py-3">Referencia</th>
                      <th className="px-4 py-3">Folio / Auth</th>
                      <th className="px-4 py-3 text-right">Importe</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-slate-100">
                    {history.map((item) => (
                      <tr
                        key={item.idTransaccion}
                        onClick={() => setDetailTx(item)}
                        className="cursor-pointer hover:bg-sky-50/70"
                      >
                        <td className="px-4 py-3 text-xs text-slate-500">
                          {item.fechaTransaccion
                            ? new Date(item.fechaTransaccion).toLocaleString('es-MX')
                            : '-'}
                        </td>
                        <td className="px-4 py-3 font-semibold text-slate-900">
                          {item.nombreProducto}
                        </td>
                        <td className="px-4 py-3 font-mono text-xs text-slate-600">
                          {item.telefonoReferencia}
                        </td>
                        <td className="px-4 py-3 font-mono text-xs text-slate-600">
                          {item.folioProveedor || item.randomString}
                        </td>
                        <td className="px-4 py-3 text-right font-bold text-emerald-700">
                          {formatMoney(item.precio)}
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}

            {histTotalPages > 1 && (
              <div className="flex items-center justify-center gap-4">
                <button
                  type="button"
                  disabled={histPage === 0}
                  onClick={() => loadHistory(histPage - 1)}
                  className="rounded-lg border px-3 py-1 text-sm disabled:opacity-40"
                >
                  Anterior
                </button>
                <span className="text-xs font-semibold text-slate-600">
                  Página {histPage + 1} de {histTotalPages}
                </span>
                <button
                  type="button"
                  disabled={histPage + 1 >= histTotalPages}
                  onClick={() => loadHistory(histPage + 1)}
                  className="rounded-lg border px-3 py-1 text-sm disabled:opacity-40"
                >
                  Siguiente
                </button>
              </div>
            )}
          </div>
        )}
      </main>

      {selectedProduct && (
        <div className="fixed inset-0 z-40 flex items-center justify-center bg-slate-950/70 p-4">
          <div className="w-full max-w-md rounded-3xl bg-white p-6 shadow-2xl">
            <h3 className="text-xl font-extrabold text-slate-900">{selectedProduct.producto}</h3>
            <p className="text-sm font-bold text-sky-700">
              {selectedProduct.servicio} • {formatMoney(selectedProduct.precio)}
            </p>
            {selectedProduct.legend && (
              <p className="mt-2 text-xs text-slate-600">{selectedProduct.legend}</p>
            )}

            {purchaseOutcome && (
              <div
                className={`mt-4 rounded-xl border p-3 text-sm ${
                  purchaseOutcome.type === 'success'
                    ? 'border-emerald-200 bg-emerald-50 text-emerald-900'
                    : purchaseOutcome.type === 'uncertain'
                      ? 'border-amber-200 bg-amber-50 text-amber-900'
                      : 'border-red-200 bg-red-50 text-red-900'
                }`}
              >
                <div className="flex items-center gap-2 font-bold">
                  {purchaseOutcome.type === 'success' && <CheckCircle2 className="h-4 w-4" />}
                  <span>{purchaseOutcome.message}</span>
                </div>
                {purchaseOutcome.detail && (
                  <p className="mt-1 font-mono text-xs">
                    Folio: {purchaseOutcome.detail.folioProveedor || purchaseOutcome.detail.randomString}{' '}
                    | Auth: {purchaseOutcome.detail.autorizacionProveedor || 'N/A'}
                  </p>
                )}
                {purchaseOutcome.type === 'uncertain' && purchaseOutcome.detail?.idTransaccion && (
                  <button
                    type="button"
                    onClick={() => handleConfirmTx(purchaseOutcome.detail!.idTransaccion)}
                    className="mt-2 rounded-lg bg-amber-600 px-3 py-1.5 text-xs font-bold text-white"
                  >
                    Verificar con confirmTx.do
                  </button>
                )}
              </div>
            )}

            <div className="mt-4 space-y-3">
              <div>
                <label className="mb-1 block text-xs font-semibold text-slate-600">
                  {selectedProduct.tipoFront === 2
                    ? 'Referencia del recibo'
                    : 'Teléfono (10 dígitos)'}
                </label>
                <input
                  type="text"
                  disabled={purchaseBusy}
                  value={referencia}
                  onChange={(e) => setReferencia(e.target.value)}
                  className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm"
                />
              </div>
              <div>
                <label className="mb-1 block text-xs font-semibold text-slate-600">
                  PIN / Contraseña de autorización
                </label>
                <input
                  type="password"
                  disabled={purchaseBusy}
                  value={pin}
                  onChange={(e) => setPin(e.target.value)}
                  className="w-full rounded-xl border border-slate-300 px-3 py-2 text-sm"
                />
              </div>
            </div>

            <div className="mt-5 flex flex-col gap-2">
              <button
                type="button"
                disabled={purchaseBusy}
                onClick={() => executePurchase()}
                className="w-full rounded-xl bg-sky-600 py-3 text-sm font-bold text-white hover:bg-sky-700 disabled:opacity-50"
              >
                {purchaseBusy ? 'Procesando compra única...' : 'Confirmar Compra'}
              </button>
              {session?.faceIdEnabled && (
                <button
                  type="button"
                  disabled={purchaseBusy}
                  onClick={() => setFacePayOpen(true)}
                  className="flex w-full items-center justify-center gap-2 rounded-xl border border-slate-300 py-2.5 text-sm font-semibold text-slate-700"
                >
                  <ScanFace className="h-4 w-4 text-sky-600" />
                  Autorizar con Face ID
                </button>
              )}
              <button
                type="button"
                onClick={() => setSelectedProduct(null)}
                className="w-full py-2 text-xs font-semibold text-slate-500 hover:underline"
              >
                Cerrar
              </button>
            </div>
          </div>
        </div>
      )}

      {detailTx && (
        <div className="fixed inset-0 z-40 flex items-center justify-center bg-slate-950/70 p-4">
          <div className="w-full max-w-md rounded-3xl bg-white p-6 shadow-2xl">
            <div className="flex items-center gap-2 text-emerald-700">
              <CheckCircle2 className="h-6 w-6" />
              <h3 className="text-lg font-extrabold text-slate-900">Detalle de Operación Exitosa</h3>
            </div>
            <div className="mt-4 space-y-2 rounded-2xl border border-slate-200 bg-slate-50 p-4 text-xs">
              <p><span className="font-semibold text-slate-500">Servicio / Producto:</span> <span className="font-bold text-slate-900">{detailTx.nombreServicio} — {detailTx.nombreProducto}</span></p>
              <p><span className="font-semibold text-slate-500">Fecha y hora:</span> {detailTx.fechaTransaccion ? new Date(detailTx.fechaTransaccion).toLocaleString('es-MX') : '-'}</p>
              <p><span className="font-semibold text-slate-500">Referencia / Teléfono:</span> <span className="font-mono">{detailTx.telefonoReferencia}</span></p>
              <p><span className="font-semibold text-slate-500">Folio proveedor:</span> <span className="font-mono">{detailTx.folioProveedor || detailTx.randomString}</span></p>
              <p><span className="font-semibold text-slate-500">Autorización:</span> <span className="font-mono">{detailTx.autorizacionProveedor || 'N/A'}</span></p>
              <p><span className="font-semibold text-slate-500">Importe:</span> <span className="font-bold text-emerald-700">{formatMoney(detailTx.precio)}</span></p>
              {detailTx.pinDigital && (
                <p><span className="font-semibold text-slate-500">PIN digital:</span> <span className="font-mono font-bold text-sky-700">{detailTx.pinDigital}</span></p>
              )}
              {detailTx.leyendaCanje && (
                <p className="text-slate-600">{detailTx.leyendaCanje}</p>
              )}
            </div>
            <button
              type="button"
              onClick={() => setDetailTx(null)}
              className="mt-4 w-full rounded-xl bg-slate-900 py-2.5 text-sm font-bold text-white hover:bg-slate-800"
            >
              Cerrar detalle
            </button>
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
