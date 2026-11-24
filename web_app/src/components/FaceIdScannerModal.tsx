import React, { useEffect, useRef, useState } from 'react';
import { AlertCircle, RefreshCw, ScanFace, ShieldCheck, X } from 'lucide-react';
import {
  descriptorDistance,
  detectLiveFaceFrame,
  formatAverageDescriptor128,
  loadFaceModels,
} from '../core/security/faceIdWeb';

interface Props {
  open: boolean;
  correo: string;
  title?: string;
  onSuccess: (descriptor: string) => void;
  onClose: () => void;
}

export const FaceIdScannerModal: React.FC<Props> = ({
  open,
  correo,
  title = 'Verificación Biométrica Facial 128-D',
  onSuccess,
  onClose,
}) => {
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const canvasRef = useRef<HTMLCanvasElement | null>(null);
  const onSuccessRef = useRef(onSuccess);
  onSuccessRef.current = onSuccess;

  const [status, setStatus] = useState('Cargando red neuronal biométrica...');
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const [livenessOk, setLivenessOk] = useState(false);
  const [progress, setProgress] = useState(0);
  const [verified, setVerified] = useState(false);
  const [attemptKey, setAttemptKey] = useState(0);

  useEffect(() => {
    if (!open) return;
    let stream: MediaStream | null = null;
    let cancelled = false;
    let rafTimer: number | null = null;

    setVerified(false);
    setErrorMsg(null);
    setLivenessOk(false);
    setProgress(0);
    setStatus('Cargando modelos neuronales de reconocimiento facial...');

    const run = async () => {
      if (!navigator.mediaDevices?.getUserMedia) {
        setErrorMsg('Este navegador no soporta cámara en vivo. Face ID biométrico requiere cámara real.');
        return;
      }

      try {
        await loadFaceModels();
        if (cancelled) return;

        setStatus('Solicitando acceso a la cámara...');
        stream = await navigator.mediaDevices.getUserMedia({
          video: { facingMode: 'user', width: { ideal: 640 }, height: { ideal: 480 } },
          audio: false,
        });
        if (cancelled) {
          stream.getTracks().forEach((t) => t.stop());
          return;
        }
        const video = videoRef.current;
        if (!video) return;
        video.srcObject = stream;
        await video.play();
      } catch (err) {
        if (!cancelled) {
          setErrorMsg(
            err instanceof Error && err.name === 'NotAllowedError'
              ? 'Permiso de cámara denegado. No es posible verificar tu rostro.'
              : 'No se pudo inicializar la cámara o los modelos biométricos.',
          );
        }
        return;
      }

      const startMs = Date.now();
      let baselineNose: { x: number; y: number } | null = null;
      let maxEar = 0;
      let minEar = 1;
      let passedLiveness = false;
      const samples: Float32Array[] = [];

      setStatus('Coloca tu rostro dentro del óvalo frente a la cámara...');

      const scanLoop = async () => {
        if (cancelled) return;
        const video = videoRef.current;
        const canvas = canvasRef.current;
        if (!video) return;

        if (Date.now() - startMs > 22000) {
          setErrorMsg('Tiempo agotado sin validar un rostro vivo. Asegúrate de tener buena luz e inténtalo de nuevo.');
          return;
        }

        const result = await detectLiveFaceFrame(video);
        if (cancelled) return;

        if (canvas && video.videoWidth > 0) {
          canvas.width = video.videoWidth;
          canvas.height = video.videoHeight;
          const ctx = canvas.getContext('2d');
          if (ctx) {
            ctx.clearRect(0, 0, canvas.width, canvas.height);
            if (result.status === 'OK') {
              const { box, landmarks } = result.detection;
              ctx.strokeStyle = passedLiveness ? '#10b981' : '#38bdf8';
              ctx.lineWidth = 3;
              ctx.strokeRect(box.x, box.y, box.width, box.height);
              ctx.fillStyle = passedLiveness ? '#34d399' : '#7dd3fc';
              for (const pt of landmarks) {
                ctx.beginPath();
                ctx.arc(pt.x, pt.y, 1.8, 0, Math.PI * 2);
                ctx.fill();
              }
            }
          }
        }

        if (result.status === 'NO_FACE') {
          setStatus('No se detecta ningún rostro. Mira directamente a la cámara.');
        } else if (result.status === 'MULTIPLE_FACES') {
          setStatus('Se detectan múltiples rostros. Solo el titular debe estar frente a la cámara.');
        } else if (result.status === 'TOO_FAR') {
          setStatus('Acércate un poco más a la cámara para extraer biometría 128-D.');
        } else {
          const { nosePoint, ear, descriptor } = result.detection;

          if (!baselineNose) {
            baselineNose = { x: nosePoint.x, y: nosePoint.y };
          }
          maxEar = Math.max(maxEar, ear);
          minEar = Math.min(minEar, ear);

          const noseDelta = Math.hypot(nosePoint.x - baselineNose.x, nosePoint.y - baselineNose.y);
          const blinkDelta = maxEar - minEar;

          if (!passedLiveness) {
            if (noseDelta >= 5.5 || blinkDelta >= 0.045) {
              passedLiveness = true;
              setLivenessOk(true);
            } else {
              setStatus('Prueba de vida: parpadea o mueve ligeramente la cabeza...');
            }
          }

          if (passedLiveness) {
            if (samples.length === 0 || descriptorDistance(samples[samples.length - 1], descriptor) < 0.45) {
              samples.push(descriptor);
              setProgress(Math.min(100, Math.round((samples.length / 3) * 100)));
              setStatus(`Extrayendo descriptor facial (${samples.length}/3)...`);
            } else {
              setStatus('Mantén el rostro estable para confirmar lectura...');
            }

            if (samples.length >= 3) {
              const vec128 = formatAverageDescriptor128(samples);
              setVerified(true);
              setStatus('Biometría facial 128-D verificada correctamente');
              setTimeout(() => {
                if (!cancelled) onSuccessRef.current(vec128);
              }, 350);
              return;
            }
          }
        }

        rafTimer = window.setTimeout(scanLoop, 180);
      };

      scanLoop();
    };

    run();

    return () => {
      cancelled = true;
      if (rafTimer !== null) window.clearTimeout(rafTimer);
      stream?.getTracks().forEach((t) => t.stop());
    };
  }, [open, attemptKey]);

  if (!open) return null;

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/80 p-4 backdrop-blur-sm">
      <div className="relative w-full max-w-md rounded-3xl border border-slate-700 bg-slate-900 p-6 text-white shadow-2xl">
        <button
          type="button"
          onClick={onClose}
          className="absolute right-4 top-4 rounded-full p-2 text-slate-400 hover:bg-slate-800 hover:text-white"
        >
          <X className="h-5 w-5" />
        </button>

        <h3 className="text-center text-lg font-bold">{title}</h3>
        <p className="mt-1 text-center text-xs text-slate-400">{correo || 'Verificación biométrica'}</p>

        <div className="relative mx-auto my-5 aspect-[4/3] w-full overflow-hidden rounded-2xl border-2 border-sky-400/70 bg-slate-950">
          <video
            ref={videoRef}
            autoPlay
            playsInline
            muted
            className="h-full w-full -scale-x-100 object-cover"
          />
          <canvas
            ref={canvasRef}
            className="pointer-events-none absolute inset-0 h-full w-full -scale-x-100 object-cover"
          />
          {verified && (
            <div className="absolute inset-0 flex items-center justify-center bg-emerald-950/60">
              <ShieldCheck className="h-20 w-20 text-emerald-400 drop-shadow-lg" />
            </div>
          )}
          {!verified && !errorMsg && (
            <div className="pointer-events-none absolute bottom-2 left-2 right-2 flex items-center justify-between rounded-lg bg-slate-950/75 px-3 py-1 text-[11px]">
              <span className={livenessOk ? 'font-bold text-emerald-400' : 'text-sky-300'}>
                {livenessOk ? 'Prueba de vida OK' : 'Esperando vida (parpadeo/movimiento)'}
              </span>
              <span className="font-mono text-slate-300">{progress}%</span>
            </div>
          )}
        </div>

        {errorMsg ? (
          <div className="space-y-3">
            <div className="flex items-start gap-2 rounded-xl border border-red-500/40 bg-red-950/50 p-3 text-xs text-red-200">
              <AlertCircle className="mt-0.5 h-4 w-4 shrink-0 text-red-400" />
              <span>{errorMsg}</span>
            </div>
            <button
              type="button"
              onClick={() => setAttemptKey((k) => k + 1)}
              className="flex w-full items-center justify-center gap-2 rounded-xl bg-sky-600 py-2.5 text-sm font-bold text-white hover:bg-sky-700"
            >
              <RefreshCw className="h-4 w-4" />
              Reintentar escaneo facial
            </button>
          </div>
        ) : (
          <div className="flex items-center justify-center gap-2 text-center text-sm font-semibold">
            <ScanFace className={`h-4 w-4 ${verified ? 'text-emerald-400' : 'text-sky-300'}`} />
            <span className={verified ? 'text-emerald-400' : 'text-sky-300'}>{status}</span>
          </div>
        )}
      </div>
    </div>
  );
};
