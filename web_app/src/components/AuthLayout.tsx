import React from 'react';
import { CheckCircle2, Lock, ScanFace, ShieldCheck } from 'lucide-react';

interface Props {
  title: string;
  subtitle: string;
  children: React.ReactNode;
  maxWidthClass?: string;
}

export const AuthLayout: React.FC<Props> = ({
  title,
  subtitle,
  children,
  maxWidthClass = 'max-w-md',
}) => {
  return (
    <div className="min-h-screen bg-[#F8FAFC] lg:grid lg:grid-cols-12">
      <aside className="hidden lg:col-span-5 lg:flex lg:flex-col lg:justify-between bg-[#0B1120] p-12 text-white">
        <div className="flex items-center gap-3">
          <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-white/10 ring-1 ring-white/15">
            <ShieldCheck className="h-5 w-5 text-emerald-400" />
          </div>
          <div>
            <p className="text-sm font-bold tracking-tight text-white">GestoPago</p>
            <p className="text-[11px] text-slate-400">Ecosistema Digital</p>
          </div>
        </div>

        <div className="max-w-md space-y-6">
          <span className="inline-flex items-center gap-1.5 rounded-full bg-white/10 px-3 py-1 text-[11px] font-semibold text-emerald-300 ring-1 ring-white/10">
            <Lock className="h-3 w-3" /> Infraestructura cifrada de grado bancario
          </span>
          <h2 className="text-3xl font-extrabold leading-tight tracking-tight text-white">
            Recargas, pagos de servicios y control total en segundos.
          </h2>
          <p className="text-sm leading-relaxed text-slate-400">
            Una sola cuenta sincronizada entre web y móvil con protección de sesión única,
            autenticación 2FA y biometría facial 128-D.
          </p>

          <ul className="space-y-3 pt-2 text-xs text-slate-300">
            <li className="flex items-center gap-2.5">
              <CheckCircle2 className="h-4 w-4 shrink-0 text-emerald-400" />
              <span>Catálogo conectado a servicios reales PuntoRed / GestoPago</span>
            </li>
            <li className="flex items-center gap-2.5">
              <ScanFace className="h-4 w-4 shrink-0 text-sky-400" />
              <span>Verificación facial neuronal 128-D con prueba de vida</span>
            </li>
            <li className="flex items-center gap-2.5">
              <ShieldCheck className="h-4 w-4 shrink-0 text-emerald-400" />
              <span>Sesión única simultánea protegida con JWT RS256 y AES-256-CBC</span>
            </li>
          </ul>
        </div>

        <p className="text-xs text-slate-500">
          GestoPago Digital • Cumplimiento OWASP &amp; Clean Architecture
        </p>
      </aside>

      <main className="flex min-h-screen items-center justify-center px-4 py-8 sm:px-6 lg:col-span-7 lg:px-12">
        <div className={`w-full ${maxWidthClass}`}>
          <div className="mb-6 flex items-center gap-2.5 lg:hidden">
            <div className="flex h-9 w-9 items-center justify-center rounded-xl bg-slate-900 text-white">
              <ShieldCheck className="h-5 w-5 text-emerald-400" />
            </div>
            <span className="text-base font-extrabold tracking-tight text-slate-900">GestoPago</span>
          </div>

          <div className="rounded-3xl border border-slate-200/80 bg-white p-6 shadow-sm sm:p-9">
            <div className="mb-6">
              <h1 className="text-2xl font-extrabold tracking-tight text-slate-900">{title}</h1>
              <p className="mt-1 text-sm text-slate-500">{subtitle}</p>
            </div>
            {children}
          </div>
        </div>
      </main>
    </div>
  );
};
