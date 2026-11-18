import { NavLink, Outlet, useLocation } from 'react-router';
import { useAuth } from '../lib/auth';
import { Button, useToast } from './ui';

// UI_SPEC 6.1 왼쪽 메뉴 + 위쪽 막대
const MENU = [
  { to: '/dashboard', label: '대시보드' },
  { to: '/flights', label: '운항편' },
  { to: '/bookings', label: '예매 현황' },
  { to: '/crew/schedule', label: '승무원 배치' },
  { to: '/crew', label: '승무원' },
  { to: '/menu', label: '메뉴·서비스' },
  { to: '/routes', label: '노선·정기 스케줄' },
  { to: '/aircraft', label: '기체' },
  { to: '/audit', label: '변경 기록' },
];
const LATER: string[] = [];
const TITLES: Record<string, string> = {
  '/dashboard': '대시보드', '/flights': '운항편', '/bookings': '예매 현황', '/crew/schedule': '승무원 배치', '/crew': '승무원', '/menu': '메뉴·서비스', '/routes': '노선·정기 스케줄', '/aircraft': '기체', '/audit': '변경 기록',
};

export function Layout() {
  const { profile, signOut } = useAuth();
  const toast = useToast();
  const { pathname } = useLocation();
  return (
    <div className="flex min-h-full flex-col md:flex-row">
      <aside className="shrink-0 bg-gradient-to-br from-navy-dark to-[#305F83] text-white md:w-[232px]">
        <div className="px-5 pt-6 pb-5 text-[13px] font-extrabold tracking-[0.15em]">
          CABIN CARE <span className="text-gold">✦</span>
          <div className="mt-1 text-[11px] font-bold tracking-[0.2em] text-white/60">OPERATIONS</div>
        </div>
        <nav className="flex flex-wrap gap-1 px-2 pb-3 md:flex-col md:flex-nowrap md:pb-0">
          {MENU.map((m) => (
            <NavLink
              key={m.to}
              to={m.to}
              end
              className={({ isActive }) =>
                `relative rounded-lg px-4 py-2.5 text-sm font-bold transition ${isActive ? 'bg-white/12 text-white before:absolute before:top-2 before:bottom-2 before:left-0 before:w-[3px] before:rounded before:bg-gold' : 'text-white/70 hover:bg-white/8 hover:text-white'}`
              }
            >
              {m.label}
            </NavLink>
          ))}
          {LATER.length > 0 && <div className="mt-4 hidden px-4 pb-1 text-[11px] font-extrabold tracking-[0.15em] text-white/40 md:block">다음 단계</div>}
          {LATER.map((l) => (
            <button
              key={l}
              type="button"
              onClick={() => toast('다음 단계에서 열립니다.')}
              className="rounded-lg px-4 py-2.5 text-left text-sm font-bold text-white/35 hover:bg-white/5"
            >
              {l}
            </button>
          ))}
        </nav>
      </aside>
      <div className="flex min-w-0 flex-1 flex-col">
        <header className="flex items-center justify-between border-b border-line bg-white px-6 py-3.5">
          <h1 className="text-[21px] font-extrabold text-navy">{TITLES[pathname] ?? ''}</h1>
          <div className="flex items-center gap-3 text-sm">
            <span className="font-bold text-ink">👤 {profile?.display_name} · <span className="text-muted">{profile?.admin_id}</span></span>
            <Button onClick={() => signOut()}>로그아웃</Button>
          </div>
        </header>
        <main className="min-w-0 flex-1 p-6">
          <Outlet />
        </main>
      </div>
    </div>
  );
}
