import React, { useMemo, useState } from 'react';
import {
  Check,
  CheckCircle2,
  ChevronDown,
  ChevronUp,
  Clock,
  Copy,
  Mail,
  Printer,
  ShieldCheck,
  X,
  XCircle,
} from 'lucide-react';
import { apiClient } from '../core/api/apiClient';
import { PaymentResult } from '../core/types';

interface Props {
  tx: PaymentResult;
  mode: 'success' | 'history';
  clienteNombre?: string;
  onClose: () => void;
  onViewHistory?: () => void;
}

const DIGIT_PATTERNS = [
  [3, 1, 2, 1],
  [2, 2, 1, 2],
  [1, 3, 2, 1],
  [2, 1, 3, 1],
  [1, 2, 1, 3],
  [3, 2, 1, 1],
  [1, 1, 3, 2],
  [2, 3, 1, 1],
  [1, 2, 3, 1],
  [3, 1, 1, 2],
];

function formatUpcChunks(upc: string): string {
  if (upc.length >= 6) {
    const mid = Math.ceil(upc.length / 2);
    return `${upc.slice(0, mid)} ${upc.slice(mid)}`;
  }
  return upc;
}

function getFriendlyRejectionSummary(raw?: string): string {
  if (!raw || !raw.trim()) {
    return 'La operación fue rechazada por el proveedor.';
  }
  const clean = raw.trim();
  if (/validIPS|isValid=false|validationCompleted=false/i.test(clean)) {
    return 'Rechazada por el proveedor: validación de origen / IP no autorizada.';
  }
  if (clean.startsWith('{') || clean.length > 90) {
    return 'La operación fue rechazada por el proveedor (Autorización -1).';
  }
  return clean;
}

function escapeHtml(input: string): string {
  return input
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function buildBarcodeBars(upc: string): Array<{ x: number; w: number }> {
  const bars: Array<{ x: number; w: number }> = [];
  let cursor = 4;
  // Guard inicio
  bars.push({ x: cursor, w: 2 });
  cursor += 4;
  bars.push({ x: cursor, w: 2 });
  cursor += 5;

  for (let i = 0; i < upc.length; i++) {
    const code = upc.charCodeAt(i);
    const pattern = DIGIT_PATTERNS[code % DIGIT_PATTERNS.length];
    for (let j = 0; j < pattern.length; j++) {
      const width = pattern[j] * 1.6;
      if (j % 2 === 0) {
        bars.push({ x: cursor, w: width });
      }
      cursor += width + 1.2;
    }
    if (i === 4) {
      // Guard central
      cursor += 1;
      bars.push({ x: cursor, w: 1.8 });
      cursor += 3.8;
      bars.push({ x: cursor, w: 1.8 });
      cursor += 4.5;
    }
  }

  // Guard final
  bars.push({ x: cursor, w: 2 });
  cursor += 4;
  bars.push({ x: cursor, w: 2 });
  return bars;
}

export const DigitalReceiptModal: React.FC<Props> = ({
  tx,
  mode,
  clienteNombre,
  onClose,
  onViewHistory,
}) => {
  const [copiedField, setCopiedField] = useState<string | null>(null);
  const [emailBusy, setEmailBusy] = useState(false);
  const [emailStatus, setEmailStatus] = useState<{ ok: boolean; msg: string } | null>(null);
  const [showTechDetail, setShowTechDetail] = useState(false);

  const isRejected = tx.estatus === 'RECHAZADA';
  const isUncertain = tx.estatus === 'EN_REVISION';
  const upc = (tx.upc || '').trim();
  const leyenda = (tx.leyendaCanje || '').trim();
  const rawRejectionMsg = (tx.mensajeProveedor || '').trim();
  const friendlyRejection = getFriendlyRejectionSummary(rawRejectionMsg);
  const hasExpandableDetail =
    isRejected && rawRejectionMsg.length > 0 && rawRejectionMsg !== friendlyRejection;
  const folio = tx.folioProveedor || tx.randomString;
  const formattedAmount = new Intl.NumberFormat('es-MX', {
    style: 'currency',
    currency: 'MXN',
  }).format(tx.precio);
  const formattedBalance = new Intl.NumberFormat('es-MX', {
    style: 'currency',
    currency: 'MXN',
  }).format(tx.saldoRestante);
  const formattedDate = tx.fechaTransaccion
    ? new Date(tx.fechaTransaccion).toLocaleString('es-MX', {
        dateStyle: 'medium',
        timeStyle: 'short',
      })
    : new Date().toLocaleString('es-MX', { dateStyle: 'medium', timeStyle: 'short' });

  const bars = useMemo(() => (upc ? buildBarcodeBars(upc) : []), [upc]);
  const totalWidth = bars.length > 0 ? bars[bars.length - 1].x + 6 : 210;

  const copyValue = async (key: string, val: string) => {
    await navigator.clipboard?.writeText(val);
    setCopiedField(key);
    setTimeout(() => setCopiedField(null), 1600);
  };

  const handleSendEmail = async () => {
    setEmailBusy(true);
    setEmailStatus(null);
    try {
      const res = await apiClient.post('/pagos/enviar-ticket', { idTransaccion: tx.idTransaccion });
      setEmailStatus({
        ok: Boolean(res.data?.enviado),
        msg: String(res.data?.mensaje || 'Respuesta recibida del servidor de correo.'),
      });
    } catch (err: unknown) {
      const axiosErr = err as { response?: { data?: { mensaje?: string } } };
      setEmailStatus({
        ok: false,
        msg: axiosErr?.response?.data?.mensaje || 'No se pudo enviar el ticket por correo.',
      });
    } finally {
      setEmailBusy(false);
    }
  };

  const copySummary = async () => {
    const summary = [
      'COMPROBANTE DIGITAL GESTOPAGO',
      `Estado: ${tx.estatus}`,
      `Fecha: ${formattedDate}`,
      clienteNombre ? `Titular: ${clienteNombre}` : null,
      `Servicio: ${tx.nombreServicio} - ${tx.nombreProducto}`,
      `Importe: ${formattedAmount}`,
      `Referencia/Número: ${tx.telefonoReferencia}`,
      `Folio: ${folio}`,
      `Autorización: ${tx.autorizacionProveedor || 'N/A'}`,
      isRejected && tx.codigoProveedor ? `Código proveedor: ${tx.codigoProveedor}` : null,
      isRejected && tx.mensajeProveedor ? `Motivo: ${tx.mensajeProveedor}` : null,
      upc ? `UPC: ${upc}` : null,
      tx.pinDigital ? `PIN Digital: ${tx.pinDigital}` : null,
      leyenda ? `Información del servicio: ${leyenda}` : null,
      mode === 'success'
        ? `${isRejected ? 'Saldo sin cambios' : 'Saldo restante'}: ${formattedBalance}`
        : null,
    ]
      .filter(Boolean)
      .join('\n');
    await copyValue('summary', summary);
  };

  const handlePrintPdf = () => {
    const win = window.open('', '_blank', 'width=460,height=720');
    if (!win) return;
    const svgRects = bars
      .map((b) => `<rect x="${b.x}" y="2" width="${b.w}" height="38" fill="#0f172a" />`)
      .join('');
    win.document.write(`
      <!doctype html>
      <html lang="es">
      <head>
        <meta charset="utf-8" />
        <title>Comprobante GestoPago - ${folio}</title>
        <style>
          body { font-family: system-ui, -apple-system, sans-serif; padding: 24px; color: #0f172a; }
          .ticket { max-width: 360px; margin: 0 auto; border: 1px solid #e2e8f0; border-radius: 16px; padding: 20px; }
          .head { text-align: center; border-bottom: 1px dashed #cbd5e1; padding-bottom: 14px; }
          .badge { display: inline-block; background: ${isRejected ? '#fef2f2' : '#ecfdf5'}; color: ${isRejected ? '#be123c' : '#047857'}; padding: 3px 10px; border-radius: 999px; font-size: 11px; font-weight: 700; }
          .amount { font-size: 28px; font-weight: 800; color: ${isRejected ? '#be123c' : '#047857'}; margin: 8px 0 2px; }
          .row { display: flex; justify-content: space-between; font-size: 12px; padding: 5px 0; }
          .lbl { color: #64748b; }
          .val { font-weight: 700; font-family: monospace; }
          .upc { text-align: center; border-top: 1px dashed #cbd5e1; margin-top: 14px; padding-top: 14px; }
        </style>
      </head>
      <body>
        <div class="ticket">
          <div class="head">
            <div style="font-weight:800;font-size:15px;">GestoPago • Comprobante Digital</div>
            <div style="font-size:11px;color:#64748b;margin-top:2px;">${formattedDate}</div>
            <div class="amount">${formattedAmount}</div>
            <span class="badge">${isRejected ? 'OPERACIÓN RECHAZADA (SIN CARGO)' : 'OPERACIÓN EXITOSA'}</span>
          </div>
          <div style="margin-top:12px;">
            ${clienteNombre ? `<div class="row"><span class="lbl">Titular</span><span class="val">${clienteNombre}</span></div>` : ''}
            <div class="row"><span class="lbl">Fecha y hora</span><span class="val">${formattedDate}</span></div>
            <div class="row"><span class="lbl">Servicio</span><span class="val">${tx.nombreServicio}</span></div>
            <div class="row"><span class="lbl">Producto</span><span class="val">${tx.nombreProducto}</span></div>
            <div class="row"><span class="lbl">Cuenta origen</span><span class="val">${tx.numCuenta}</span></div>
            <div class="row"><span class="lbl">Referencia</span><span class="val">${tx.telefonoReferencia}</span></div>
            <div class="row"><span class="lbl">Folio</span><span class="val">${folio}</span></div>
            <div class="row"><span class="lbl">Autorización</span><span class="val">${tx.autorizacionProveedor || 'N/A'}</span></div>
            ${isRejected && tx.codigoProveedor ? `<div class="row"><span class="lbl">Código proveedor</span><span class="val">${tx.codigoProveedor}</span></div>` : ''}
            ${isRejected ? `<div style="margin-top:8px;padding:8px;border-radius:8px;background:#fef2f2;color:#9f1239;font-size:11px;"><strong>Motivo:</strong> ${friendlyRejection}</div>` : ''}
            ${upc ? `<div class="row"><span class="lbl">UPC</span><span class="val">${upc}</span></div>` : ''}
            ${tx.pinDigital ? `<div class="row"><span class="lbl">PIN Digital</span><span class="val">${tx.pinDigital}</span></div>` : ''}
          </div>
          ${upc ? `<div class="upc">
            <svg viewBox="0 0 ${totalWidth} 44" width="220" height="44">${svgRects}</svg>
            <div style="font-family:monospace;font-size:13px;font-weight:800;letter-spacing:3px;margin-top:4px;">${formatUpcChunks(upc)}</div>
          </div>` : ''}
          ${leyenda ? `<div style="margin-top:12px;padding:10px 12px;border-radius:10px;background:#f8fafc;border:1px solid #e2e8f0;font-size:11px;line-height:1.45;color:#475569;"><div style="font-size:9px;font-weight:700;text-transform:uppercase;letter-spacing:0.06em;color:#64748b;margin-bottom:4px;">Información del servicio</div>${escapeHtml(leyenda)}</div>` : ''}
        </div>
        <script>window.onload = () => { window.print(); };</script>
      </body>
      </html>
    `);
    win.document.close();
  };

  return (
    <div className="fixed inset-0 z-50 flex items-end justify-center bg-slate-950/75 p-0 backdrop-blur-sm sm:items-center sm:p-4">
      <div className="max-h-[92vh] w-full max-w-md overflow-y-auto rounded-t-3xl bg-white shadow-2xl sm:rounded-3xl">
        {/* Cabecera estilo fintech bancaria */}
        <div className="relative bg-[#0B1120] px-6 pb-6 pt-5 text-white">
          <button
            type="button"
            onClick={onClose}
            aria-label="Cerrar comprobante"
            className="absolute right-4 top-4 rounded-full p-1.5 text-slate-400 transition hover:bg-white/10 hover:text-white"
          >
            <X className="h-5 w-5" />
          </button>

          <div className="flex items-center gap-2 text-xs font-semibold text-slate-300">
            <ShieldCheck className="h-4 w-4 text-emerald-400" />
            <span>GestoPago • Comprobante Digital</span>
          </div>

          <div className="mt-4 flex items-center justify-between gap-3">
            <div>
              <span
                className={`inline-flex items-center gap-1 rounded-full px-2.5 py-0.5 text-[11px] font-bold ring-1 ${
                  isRejected
                    ? 'bg-rose-500/20 text-rose-300 ring-rose-500/30'
                    : isUncertain
                      ? 'bg-amber-500/20 text-amber-300 ring-amber-500/30'
                      : 'bg-emerald-500/20 text-emerald-300 ring-emerald-500/30'
                }`}
              >
                {isRejected ? (
                  <XCircle className="h-3 w-3" />
                ) : isUncertain ? (
                  <Clock className="h-3 w-3" />
                ) : (
                  <CheckCircle2 className="h-3 w-3" />
                )}
                {isRejected
                  ? mode === 'success'
                    ? 'Pago rechazado'
                    : 'Operación rechazada'
                  : isUncertain
                    ? 'En revisión'
                    : mode === 'success'
                      ? 'Pago confirmado'
                      : 'Operación aprobada'}
              </span>
              <p className="mt-2 text-3xl font-extrabold tracking-tight tabular-nums">
                {formattedAmount}
              </p>
              <p className="mt-0.5 text-xs text-slate-300">
                {tx.nombreServicio} • {tx.nombreProducto}
              </p>
            </div>
          </div>
          <p className="mt-2 text-[11px] text-slate-400">{formattedDate}</p>
        </div>

        {/* Separador perforado tipo ticket */}
        <div className="relative flex items-center bg-slate-50 px-4">
          <div className="-ml-6 h-5 w-5 rounded-full bg-slate-950/75" />
          <div className="flex-1 border-t-2 border-dashed border-slate-200" />
          <div className="-mr-6 h-5 w-5 rounded-full bg-slate-950/75" />
        </div>

        <div className="space-y-4 bg-slate-50 px-6 pb-6 pt-4">
          {/* Detalle estructurado */}
          <div className="space-y-2.5 rounded-2xl border border-slate-200/80 bg-white p-4 text-xs shadow-sm">
            {clienteNombre && (
              <div className="flex items-center justify-between gap-2">
                <span className="text-slate-500">Titular</span>
                <span className="truncate font-semibold text-slate-900">{clienteNombre}</span>
              </div>
            )}
            <div className="flex items-center justify-between gap-2">
              <span className="text-slate-500">Fecha y hora</span>
              <span className="truncate font-semibold text-slate-900">{formattedDate}</span>
            </div>
            <div className="flex items-center justify-between gap-2">
              <span className="text-slate-500">Servicio</span>
              <span className="truncate font-semibold text-slate-900">{tx.nombreServicio}</span>
            </div>
            <div className="flex items-center justify-between gap-2">
              <span className="text-slate-500">Producto</span>
              <span className="truncate font-bold text-slate-900">{tx.nombreProducto}</span>
            </div>
            <div className="flex items-center justify-between gap-2">
              <span className="text-slate-500">Cuenta origen</span>
              <span className="font-mono font-semibold text-slate-900">{tx.numCuenta}</span>
            </div>
            <div className="flex items-center justify-between gap-2">
              <span className="text-slate-500">Número / Referencia</span>
              <span className="font-mono font-bold text-slate-900">{tx.telefonoReferencia}</span>
            </div>
            <div className="flex items-center justify-between gap-2">
              <span className="text-slate-500">Folio proveedor</span>
              <button
                type="button"
                onClick={() => copyValue('folio', folio)}
                className="inline-flex items-center gap-1.5 font-mono font-bold text-slate-900 hover:text-emerald-700"
              >
                <span>{folio}</span>
                {copiedField === 'folio' ? (
                  <Check className="h-3.5 w-3.5 text-emerald-600" />
                ) : (
                  <Copy className="h-3.5 w-3.5 text-slate-400" />
                )}
              </button>
            </div>
            <div className="flex items-center justify-between gap-2">
              <span className="text-slate-500">No. Autorización</span>
              <span className="font-mono font-semibold text-slate-900">
                {tx.autorizacionProveedor || 'N/A'}
              </span>
            </div>
            {upc && (
              <div className="flex items-center justify-between gap-2 rounded-xl bg-slate-50 px-2.5 py-2">
                <span className="font-semibold text-slate-700">UPC</span>
                <button
                  type="button"
                  onClick={() => copyValue('upc', upc)}
                  className="inline-flex items-center gap-1.5 font-mono text-xs font-extrabold tracking-wider text-slate-900 hover:text-emerald-700"
                >
                  <span>{upc}</span>
                  {copiedField === 'upc' ? (
                    <Check className="h-3.5 w-3.5 text-emerald-600" />
                  ) : (
                    <Copy className="h-3.5 w-3.5 text-slate-400" />
                  )}
                </button>
              </div>
            )}

            {tx.pinDigital && (
              <div className="rounded-xl border border-emerald-200 bg-emerald-50/70 p-2.5">
                <div className="flex items-center justify-between">
                  <span className="font-semibold text-emerald-800">PIN digital</span>
                  <span className="font-mono text-xs font-extrabold text-emerald-900">
                    {tx.pinDigital}
                  </span>
                </div>
              </div>
            )}

            {leyenda && (
              <div className="rounded-xl border border-slate-200 bg-slate-50/90 p-3 text-[11px] leading-relaxed text-slate-600">
                <p className="mb-1 text-[10px] font-bold uppercase tracking-wider text-slate-500">
                  Información del servicio
                </p>
                <p>{leyenda}</p>
              </div>
            )}

            {isRejected && (
              <div className="rounded-xl border border-rose-200 bg-rose-50/80 p-3 text-rose-900">
                <div className="flex items-center justify-between gap-2">
                  <span className="font-bold text-rose-800">No se descontó saldo de tu cuenta</span>
                  {tx.codigoProveedor && (
                    <span className="rounded-md bg-rose-100 px-2 py-0.5 font-mono text-[10px] font-bold text-rose-800">
                      Cód. {tx.codigoProveedor}
                    </span>
                  )}
                </div>
                <p className="mt-1.5 text-[11px] font-medium leading-snug text-rose-800">
                  {friendlyRejection}
                </p>
                {hasExpandableDetail && (
                  <div className="mt-2">
                    <button
                      type="button"
                      onClick={() => setShowTechDetail((v) => !v)}
                      className="inline-flex items-center gap-1 text-[11px] font-bold text-rose-700 underline-offset-2 hover:underline"
                    >
                      <span>{showTechDetail ? 'Ocultar detalle técnico' : 'Ver detalle técnico'}</span>
                      {showTechDetail ? (
                        <ChevronUp className="h-3.5 w-3.5" />
                      ) : (
                        <ChevronDown className="h-3.5 w-3.5" />
                      )}
                    </button>
                    {showTechDetail && (
                      <div className="mt-1.5 max-h-28 overflow-y-auto rounded-lg border border-rose-200/80 bg-white/80 p-2 font-mono text-[10px] break-all leading-relaxed text-rose-900">
                        {rawRejectionMsg}
                      </div>
                    )}
                  </div>
                )}
              </div>
            )}

            {mode === 'success' && (
              <div className="flex items-center justify-between border-t border-slate-100 pt-2.5">
                <span className="font-semibold text-slate-600">
                  {isRejected ? 'Saldo sin cambios' : 'Saldo restante'}
                </span>
                <span
                  className={`font-extrabold tabular-nums ${
                    isRejected ? 'text-slate-700' : 'text-emerald-700'
                  }`}
                >
                  {formattedBalance}
                </span>
              </div>
            )}
          </div>

          {/* Bloque visual de código de barras UPC (solo si GestoPago devolvió UPC real) */}
          {upc && (
            <div className="rounded-2xl border border-slate-200/80 bg-white p-3.5 text-center shadow-sm">
              <p className="mb-1.5 text-[10px] font-bold uppercase tracking-widest text-slate-400">
                Código Universal de Producto • UPC
              </p>
              <svg
                viewBox={`0 0 ${totalWidth} 42`}
                className="mx-auto h-11 w-full max-w-[230px]"
                role="img"
                aria-label={`Código de barras UPC ${upc}`}
              >
                {bars.map((b, idx) => (
                  <rect key={idx} x={b.x} y={1} width={b.w} height={40} fill="#0f172a" rx={0.4} />
                ))}
              </svg>
              <p className="mt-1 font-mono text-xs font-extrabold tracking-[0.28em] text-slate-800">
                {formatUpcChunks(upc)}
              </p>
            </div>
          )}

          {emailStatus && (
            <div
              className={`rounded-xl border px-3 py-2 text-xs font-semibold ${
                emailStatus.ok
                  ? 'border-emerald-200 bg-emerald-50 text-emerald-800'
                  : 'border-amber-200 bg-amber-50 text-amber-900'
              }`}
            >
              {emailStatus.msg}
            </div>
          )}

          {/* Botones de acción */}
          <div className="grid grid-cols-3 gap-2">
            <button
              type="button"
              disabled={emailBusy}
              onClick={handleSendEmail}
              className="inline-flex h-10 items-center justify-center gap-1.5 rounded-xl border border-slate-200 bg-white px-2 text-xs font-bold text-slate-700 transition hover:bg-slate-100 disabled:opacity-50"
            >
              <Mail className="h-3.5 w-3.5" />
              {emailBusy ? 'Enviando...' : 'Correo'}
            </button>
            <button
              type="button"
              onClick={handlePrintPdf}
              className="inline-flex h-10 items-center justify-center gap-1.5 rounded-xl border border-slate-200 bg-white px-2 text-xs font-bold text-slate-700 transition hover:bg-slate-100"
            >
              <Printer className="h-3.5 w-3.5" />
              PDF
            </button>
            <button
              type="button"
              onClick={copySummary}
              className="inline-flex h-10 items-center justify-center gap-1.5 rounded-xl border border-slate-200 bg-white px-2 text-xs font-bold text-slate-700 transition hover:bg-slate-100"
            >
              {copiedField === 'summary' ? (
                <Check className="h-3.5 w-3.5 text-emerald-600" />
              ) : (
                <Copy className="h-3.5 w-3.5" />
              )}
              {copiedField === 'summary' ? 'Copiado' : 'Copiar'}
            </button>
          </div>

          <div className="flex gap-2.5">
            {mode === 'success' && onViewHistory && (
              <button
                type="button"
                onClick={onViewHistory}
                className="h-11 flex-1 rounded-xl border border-slate-200 bg-white text-xs font-bold text-slate-700 hover:bg-slate-100"
              >
                Ver historial
              </button>
            )}
            <button
              type="button"
              onClick={onClose}
              className="h-11 flex-1 rounded-xl bg-slate-900 text-xs font-bold text-white hover:bg-slate-800"
            >
              Listo
            </button>
          </div>
        </div>
      </div>
    </div>
  );
};
