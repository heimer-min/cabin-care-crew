import { useState, type FormEvent } from 'react';
import { Navigate } from 'react-router';
import { useAuth } from '../lib/auth';
import { Button, Field, inputClass } from '../components/ui';

// UI_SPEC 6.2
export function Login() {
  const { session, signIn } = useAuth();
  const [id, setId] = useState('');
  const [pw, setPw] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  if (session) return <Navigate to="/dashboard" replace />;

  async function submit(e: FormEvent) {
    e.preventDefault();
    setBusy(true);
    setError(null);
    try {
      await signIn(id, pw);
    } catch (err) {
      setError(err instanceof Error ? err.message : '로그인하지 못했습니다.');
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="flex min-h-full items-center justify-center bg-gradient-to-br from-navy-dark to-[#305F83] p-4">
      <form onSubmit={submit} className="w-full max-w-[380px] rounded-2xl bg-white p-8 shadow-2xl">
        <div className="text-[13px] font-extrabold tracking-[0.15em] text-navy">
          CABIN CARE <span className="text-gold">✦</span> <span className="text-[11px] tracking-[0.2em] text-muted">OPERATIONS</span>
        </div>
        <h1 className="mt-3 mb-6 text-2xl font-extrabold text-navy">운영 관리자 로그인</h1>
        <div className="flex flex-col gap-4">
          <Field label="아이디">
            <input className={inputClass} value={id} onChange={(e) => setId(e.target.value)} placeholder="admin01" autoComplete="username" autoFocus required />
          </Field>
          <Field label="비밀번호">
            <input className={inputClass} type="password" value={pw} onChange={(e) => setPw(e.target.value)} autoComplete="current-password" required />
          </Field>
          {error && <p className="text-sm font-bold text-danger" role="alert">{error}</p>}
          <Button variant="primary" type="submit" disabled={busy} className="mt-2 h-11 w-full">
            {busy ? '로그인 중…' : '로그인'}
          </Button>
        </div>
      </form>
    </div>
  );
}
