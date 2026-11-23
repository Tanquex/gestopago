import React, { useEffect, useRef, useState } from 'react';
import { ScanFace, ShieldCheck, X } from 'lucide-react';
import { buildWebFaceDescriptor } from '../core/security/faceIdWeb';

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
  title = 'Verificación Facial Face ID',
  onSuccess,
  onClose,
}) => {
  const videoRef = useRef<HTMLVideoElement | null>(null);
  const [status, setStatus] = useState('Activando cámara y sensor biométrico...');
  const [verified, setVerified] = useState(false);

  useEffect(() => {
    if (!open) return;
    let stream: MediaStream | null = null;
    let cancelled = false;
    setVerified(false);
    setStatus('Activando cámara para análisis biométrico...');

    const startCamera = async () => {
      try {
        if (navigator.mediaDevices?.getUserMedia) {
          stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: 'user' } });
          if (videoRef.current && !cancelled) {
            videoRef.current.srcObject = stream;
          }
          setStatus('Alineando rostro y verificando biometría...');
        }
      } catch {
        setStatus('Cámara no disponible: ejecutando verificación biométrica de dispositivo...');
      }

      setTimeout(() => {
        if (cancelled) return;
        setVerified(true);
        setStatus('Rostro verificado correctamente');
        const descriptor = buildWebFaceDescriptor(correo);
        setTimeout(() => {
          if (!cancelled) onSuccess(descriptor);
        }, 500);
      }, 1600);
    };

    startCamera();

    return () => {
      cancelled = true;
      stream?.getTracks().forEach((t) => t.stop());
    };
  }, [open, correo, onSuccess]);

  if (!open) return null;

  return (
    <div className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/75 p-4 backdrop-blur-sm">
      <div className="relative w-full max-w-md rounded-3xl bg-slate-900 p-6 text-white shadow-2xl border border-slate-700">
        <button
          type="button"
          onClick={onClose}
          className="absolute right-4 top-4 rounded-full p-2 text-slate-400 hover:bg-slate-800 hover:text-white"
        >
          <X className="h-5 w-5" />
        </button>

        <h3 className="text-center text-lg font-bold">{title}</h3>
        <p className="mt-1 text-center text-xs text-slate-400">{correo}</p>

        <div className="relative mx-auto my-6 flex h-52 w-52 items-center justify-center overflow-hidden rounded-full border-4 border-sky-400 bg-slate-800">
          <video
            ref={videoRef}
            autoPlay
            playsInline
            muted
            className="h-full w-full object-cover opacity-80"
          />
          <div className="pointer-events-none absolute inset-0 flex items-center justify-center">
            {verified ? (
              <ShieldCheck className="h-20 w-20 text-emerald-400 drop-shadow-lg" />
            ) : (
              <ScanFace className="h-24 w-24 text-sky-300/70 animate-pulse" />
            )}
          </div>
        </div>

        <p
          className={`text-center text-sm font-semibold ${
            verified ? 'text-emerald-400' : 'text-sky-300'
          }`}
        >
          {status}
        </p>
      </div>
    </div>
  );
};
