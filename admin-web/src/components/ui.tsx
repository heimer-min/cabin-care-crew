import { createContext, useCallback, useContext, useEffect, useRef, useState, type ButtonHTMLAttributes, type ReactNode } from 'react';

// UI_SPEC 6.1 공통 부품

type Variant = 'primary' | 'secondary' | 'danger';
const VARIANT: Record<Variant, string> = {
  primary: 'bg-navy text-white hover:bg-navy-dark disabled:opacity-40',
  secondary: 'bg-white text-navy border border-line hover:bg-panel disabled:opacity-40',
  danger: 'bg-white text-danger border border-[#F3C7C7] hover:bg-[#FDECEC] disabled:opacity-40',
};

export function Button({ variant = 'secondary', className = '', ...rest }: ButtonHTMLAttributes<HTMLButtonElement> & { variant?: Variant }) {
  return (
    <button
      {...rest}
      className={`inline-flex h-9 items-center justify-center gap-1 rounded-[10px] px-3.5 text-sm font-bold whitespace-nowrap transition active:scale-[0.98] disabled:cursor-not-allowed ${VARIANT[variant]} ${className}`}
    />
  );
}

export function Badge({ tone, children }: { tone: 'blue' | 'green' | 'gray' | 'red' | 'orange' | 'gold'; children: ReactNode }) {
  const t = {
    blue: 'bg-[#E3EFFA] text-[#215A8C]',
    green: 'bg-[#E4F4EA] text-[#21653F]',
    gray: 'bg-[#EEF1F4] text-muted',
    red: 'bg-[#FDECEC] text-danger',
    orange: 'bg-[#FFF1DC] text-[#A35F00]',
    gold: 'bg-[#F6EEDC] text-[#8A6116]',
  }[tone];
  return <span className={`inline-flex items-center rounded-full px-2.5 py-0.5 text-xs font-extrabold whitespace-nowrap ${t}`}>{children}</span>;
}

export function Card({ children, className = '' }: { children: ReactNode; className?: string }) {
  return <div className={`rounded-[14px] border border-line bg-white ${className}`}>{children}</div>;
}

export function Field({ label, children, hint }: { label: string; children: ReactNode; hint?: string }) {
  return (
    <label className="flex flex-col gap-1">
      <span className="text-xs font-extrabold text-muted">{label}</span>
      {children}
      {hint && <span className="text-xs text-muted">{hint}</span>}
    </label>
  );
}

export const inputClass =
  'h-9 rounded-[10px] border border-line bg-white px-3 text-sm text-ink outline-none focus:border-blue focus:ring-2 focus:ring-gold/40 disabled:bg-panel';

/** 가운데 대화상자 (native <dialog>) */
export function Dialog({ open, title, onClose, children, footer, width = 520 }: {
  open: boolean; title: string; onClose: () => void; children: ReactNode; footer?: ReactNode; width?: number;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const d = ref.current;
    if (!d) return;
    if (open && !d.open) d.showModal();
    if (!open && d.open) d.close();
  }, [open]);
  return (
    <dialog
      ref={ref}
      onCancel={(e) => { e.preventDefault(); onClose(); }}
      className="m-auto rounded-2xl border-0 p-0 shadow-2xl"
      style={{ width: `min(${width}px, calc(100vw - 32px))` }}
    >
      {open && (
        <div className="flex flex-col">
          <div className="border-b border-line px-6 py-4 text-lg font-extrabold text-navy">{title}</div>
          <div className="max-h-[70vh] overflow-y-auto px-6 py-5">{children}</div>
          {footer && <div className="flex justify-end gap-2 border-t border-line bg-panel px-6 py-3">{footer}</div>}
        </div>
      )}
    </dialog>
  );
}

/** 확인창 (결항·삭제처럼 되돌리기 어려운 일) */
export function useConfirm() {
  const [state, setState] = useState<{ title: string; body: string; ok: string; danger: boolean; resolve: (v: boolean) => void } | null>(null);
  const confirm = useCallback(
    (title: string, body: string, ok = '확인', danger = false) =>
      new Promise<boolean>((resolve) => setState({ title, body, ok, danger, resolve })),
    [],
  );
  const close = (v: boolean) => { state?.resolve(v); setState(null); };
  const node = (
    <Dialog
      open={!!state}
      title={state?.title ?? ''}
      onClose={() => close(false)}
      width={440}
      footer={<>
        <Button onClick={() => close(false)}>취소</Button>
        <Button variant={state?.danger ? 'danger' : 'primary'} onClick={() => close(true)}>{state?.ok}</Button>
      </>}
    >
      <p className="text-sm leading-relaxed whitespace-pre-line">{state?.body}</p>
    </Dialog>
  );
  return { confirm, confirmNode: node };
}

// 알림(토스트): 오른쪽 아래, 3초
type Toast = { id: number; text: string; ok: boolean };
const ToastCtx = createContext<(text: string, ok?: boolean) => void>(() => {});
export const useToast = () => useContext(ToastCtx);

export function ToastProvider({ children }: { children: ReactNode }) {
  const [list, setList] = useState<Toast[]>([]);
  const push = useCallback((text: string, ok = true) => {
    const id = Date.now() + Math.random();
    setList((l) => [...l, { id, text, ok }]);
    setTimeout(() => setList((l) => l.filter((t) => t.id !== id)), 3000);
  }, []);
  return (
    <ToastCtx.Provider value={push}>
      {children}
      <div className="pointer-events-none fixed right-5 bottom-5 z-50 flex flex-col gap-2" role="status" aria-live="polite">
        {list.map((t) => (
          <div key={t.id} className={`rounded-xl px-4 py-3 text-sm font-bold shadow-lg ${t.ok ? 'bg-[#EAF6EE] text-[#21653F]' : 'bg-[#FDECEC] text-danger'}`}>
            {t.text}
          </div>
        ))}
      </div>
    </ToastCtx.Provider>
  );
}

export function Empty({ children }: { children: ReactNode }) {
  return <div className="px-6 py-14 text-center text-sm text-muted">{children}</div>;
}
