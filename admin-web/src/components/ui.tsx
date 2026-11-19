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

// ⋯ 메뉴 (UI_SPEC 6.1, v4.6): 바깥을 누르거나 Esc를 누르면 닫힘, 고르면 닫힘, 다른 메뉴를 열면 닫힘
const MENU_OPEN = 'cabin-menu-open';
export function MenuButton({ children, label = '메뉴', width = 144 }: { children: (close: () => void) => ReactNode; label?: string; width?: number }) {
  const [open, setOpen] = useState(false);
  const [pos, setPos] = useState<{ top?: number; bottom?: number; left: number } | null>(null);
  const ref = useRef<HTMLDivElement>(null);
  const btn = useRef<HTMLButtonElement>(null);
  const id = useRef(Math.random().toString(36).slice(2));
  useEffect(() => {
    if (!open) return;
    const onDown = (e: PointerEvent) => { if (!ref.current?.contains(e.target as Node)) setOpen(false); };
    const onKey = (e: KeyboardEvent) => { if (e.key === 'Escape') { e.stopPropagation(); setOpen(false); } };
    const onOther = (e: Event) => { if ((e as CustomEvent).detail !== id.current) setOpen(false); };
    const onScroll = () => setOpen(false); // 화면 기준 위치라 밀면 닫음
    document.addEventListener('pointerdown', onDown, true);
    document.addEventListener('keydown', onKey, true);
    window.addEventListener(MENU_OPEN, onOther);
    window.addEventListener('scroll', onScroll, true);
    window.addEventListener('resize', onScroll);
    return () => {
      document.removeEventListener('pointerdown', onDown, true);
      document.removeEventListener('keydown', onKey, true);
      window.removeEventListener(MENU_OPEN, onOther);
      window.removeEventListener('scroll', onScroll, true);
      window.removeEventListener('resize', onScroll);
    };
  }, [open]);
  const toggle = () => {
    if (!open) {
      window.dispatchEvent(new CustomEvent(MENU_OPEN, { detail: id.current }));
      // 표 카드(가로 스크롤)에 잘리지 않게 화면 기준으로, 아래 공간이 모자라면 위로
      const r = btn.current!.getBoundingClientRect();
      const left = Math.max(8, r.right - width);
      setPos(window.innerHeight - r.bottom < 280 ? { bottom: window.innerHeight - r.top + 4, left } : { top: r.bottom + 4, left });
    }
    setOpen((v) => !v);
  };
  return (
    // 표의 줄 누르기(상세 열기)로 전달하지 않음
    <div ref={ref} className="relative inline-block" onClick={(e) => e.stopPropagation()}>
      <button ref={btn} type="button" aria-label={label} aria-haspopup="menu" aria-expanded={open} onClick={toggle}
        className={`rounded-lg px-2 py-1 text-lg leading-none text-muted hover:bg-panel ${open ? 'bg-panel text-navy' : ''}`}>⋯</button>
      {open && pos && (
        <div role="menu" className="fixed z-40 flex flex-col rounded-xl border border-line bg-white p-1 text-left text-sm shadow-lg" style={{ width, ...pos }}>
          {children(() => setOpen(false))}
        </div>
      )}
    </div>
  );
}

export function MenuItem({ children, onClick, danger, close }: { children: ReactNode; onClick: () => void; danger?: boolean; close: () => void }) {
  return (
    <button type="button" role="menuitem" onClick={() => { close(); onClick(); }}
      className={`rounded-lg px-3 py-2 text-left font-bold hover:bg-panel ${danger ? 'text-danger' : 'text-ink'}`}>
      {children}
    </button>
  );
}

// 숫자 칸 (v4.7): 글자로 받아서 '0'을 지우고 새로 칠 수 있게 (type=number + Number()는 빈 칸을 0으로 되돌려 '04000'이 됨)
// 쉼표는 보기에만, 칸을 비우고 나가면 min(없으면 0)
export function NumberInput({ value, onChange, min = 0, max, comma = false, className = '', ...rest }: {
  value: number; onChange: (v: number) => void; min?: number; max?: number; comma?: boolean; className?: string;
  'aria-label'?: string; placeholder?: string;
}) {
  const show = (n: number) => (comma ? n.toLocaleString('ko-KR') : String(n));
  const [text, setText] = useState(show(value));
  const digits = (s: string) => s.replace(/[^0-9]/g, '');
  // 밖에서 값이 바뀌면(초기화·버튼) 칸도 따라감. 치는 중(빈 칸 포함)에는 그대로
  useEffect(() => {
    if ((digits(text) === '' ? null : Number(digits(text))) !== value) setText(show(value));
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [value]);
  return (
    <input {...rest} type="text" inputMode="numeric" className={`${inputClass} num ${className}`} value={text}
      onFocus={(e) => e.target.select()}
      onChange={(e) => {
        const d = digits(e.target.value).replace(/^0+(?=\d)/, '');
        if (d === '') { setText(''); return; }
        let n = Number(d);
        if (max != null && n > max) n = max;
        setText(comma ? n.toLocaleString('ko-KR') : String(n));
        onChange(n);
      }}
      onBlur={() => {
        const d = digits(text);
        const n = Math.max(min, d === '' ? min : Number(d));
        setText(show(n));
        if (n !== value) onChange(n);
      }} />
  );
}

/** '930' · '0930' · '9:30' → '09:30', 아니면 null */
export function parseClock(s: string): string | null {
  const t = s.trim();
  const m = t.match(/^(\d{1,2}):?(\d{2})$/);
  if (!m) return null;
  const h = Number(m[1]), mi = Number(m[2]);
  if (h > 23 || mi > 59) return null;
  return `${String(h).padStart(2, '0')}:${String(mi).padStart(2, '0')}`;
}

// 시각 칸 (v4.7): 숫자로 바로 침 — 0930 → 09:30. 브라우저 시각 칸(오전/오후 칸 나눔)보다 빠름
export function TimeInput({ value, onChange, className = '', ...rest }: {
  value: string; onChange: (v: string) => void; className?: string; 'aria-label'?: string;
}) {
  const [text, setText] = useState(value);
  useEffect(() => {
    if (parseClock(text) !== value) setText(value);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [value]);
  const bad = parseClock(text) === null;
  return (
    <input {...rest} type="text" inputMode="numeric" maxLength={5} placeholder="09:30"
      className={`${inputClass} num w-24 ${bad ? 'border-danger' : ''} ${className}`} value={text}
      onFocus={(e) => e.target.select()}
      onChange={(e) => {
        let s = e.target.value.replace(/[^0-9:]/g, '');
        if (/^\d{4}$/.test(s)) s = `${s.slice(0, 2)}:${s.slice(2)}`; // 0930 → 09:30 (930은 그대로 두고 나갈 때 09:30)
        setText(s);
        const c = parseClock(s);
        if (c) onChange(c);
      }}
      onBlur={() => { const c = parseClock(text); setText(c ?? value); }} />
  );
}
