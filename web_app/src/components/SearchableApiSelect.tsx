import React, { useEffect, useRef, useState } from 'react';
import { ChevronDown, Loader2 } from 'lucide-react';

interface OptionItem {
  label: string;
  sublabel?: string;
}

interface Props {
  label: string;
  placeholder: string;
  value: string;
  borderClass: string;
  fetchOptions: (query: string) => Promise<OptionItem[]>;
  onChange: (val: string) => void;
  onBlur?: () => void;
}

export const SearchableApiSelect: React.FC<Props> = ({
  label,
  placeholder,
  value,
  borderClass,
  fetchOptions,
  onChange,
  onBlur,
}) => {
  const [open, setOpen] = useState(false);
  const [loading, setLoading] = useState(false);
  const [options, setOptions] = useState<OptionItem[]>([]);
  const containerRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    const handleOutside = (e: MouseEvent) => {
      if (containerRef.current && !containerRef.current.contains(e.target as Node)) {
        setOpen(false);
      }
    };
    document.addEventListener('mousedown', handleOutside);
    return () => document.removeEventListener('mousedown', handleOutside);
  }, []);

  useEffect(() => {
    if (!open) return;
    let cancelled = false;
    setLoading(true);
    const timer = window.setTimeout(async () => {
      try {
        const res = await fetchOptions(value.trim());
        if (!cancelled) setOptions(res);
      } catch {
        if (!cancelled) setOptions([]);
      } finally {
        if (!cancelled) setLoading(false);
      }
    }, 280);
    return () => {
      cancelled = true;
      window.clearTimeout(timer);
    };
  }, [open, value, fetchOptions]);

  return (
    <div ref={containerRef} className="relative">
      <label className="mb-1 block text-xs font-semibold text-slate-600">{label}</label>
      <div className="relative">
        <input
          type="text"
          maxLength={100}
          value={value}
          placeholder={placeholder}
          onFocus={() => setOpen(true)}
          onBlur={onBlur}
          onChange={(e) => {
            onChange(e.target.value);
            setOpen(true);
          }}
          className={`h-10 w-full rounded-xl border bg-slate-50/50 pl-3 pr-9 text-sm text-slate-900 transition focus:bg-white focus:outline-none ${borderClass}`}
        />
        <button
          type="button"
          tabIndex={-1}
          onClick={() => setOpen((o) => !o)}
          className="absolute right-2.5 top-2.5 text-slate-400 hover:text-slate-700"
        >
          {loading ? <Loader2 className="h-4 w-4 animate-spin" /> : <ChevronDown className="h-4 w-4" />}
        </button>
      </div>

      {open && (
        <div className="absolute z-30 mt-1 max-h-52 w-full overflow-y-auto rounded-2xl border border-slate-200 bg-white p-1.5 shadow-xl">
          {loading && options.length === 0 ? (
            <p className="px-3 py-2 text-xs text-slate-500">Consultando catálogo real...</p>
          ) : options.length === 0 ? (
            <p className="px-3 py-2 text-xs text-slate-500">
              Sin coincidencias en catálogo externo. Puedes conservar tu texto validado.
            </p>
          ) : (
            options.map((opt) => (
              <button
                key={`${opt.label}-${opt.sublabel || ''}`}
                type="button"
                onMouseDown={(e) => {
                  e.preventDefault();
                  onChange(opt.label);
                  setOpen(false);
                }}
                className="flex w-full items-center justify-between rounded-xl px-3 py-2 text-left text-xs hover:bg-slate-100"
              >
                <span className="font-semibold text-slate-900">{opt.label}</span>
                {opt.sublabel && <span className="text-[11px] text-slate-400">{opt.sublabel}</span>}
              </button>
            ))
          )}
        </div>
      )}
    </div>
  );
};
