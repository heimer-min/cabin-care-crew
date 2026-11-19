import { Link, NavLink, Outlet, useLocation } from 'react-router';
import { useAuth } from '../lib/auth';
import { flightLabel } from '../lib/time';
import { Button } from './ui';

// UI_SPEC 6.1 왼쪽 메뉴(사이드바, 업무 묶음) + 위쪽 막대(제목·설명·경로)
const MENU: { group: string | null; items: { to: string; label: string; desc: string }[] }[] = [
  { group: null, items: [{ to: '/dashboard', label: '대시보드', desc: '오늘 운항과 기내 서비스 현황을 한눈에 봅니다.' }] },
  {
    group: '운항 관리',
    items: [
      { to: '/flights', label: '운항편', desc: '편별 상태·예약·승무원을 관리합니다.' },
      { to: '/schedules', label: '정기 스케줄', desc: '편명별 운항 시각·요일·기간을 정합니다. 운항편은 여기서 만듭니다.' },
      { to: '/aircraft', label: '기체', desc: '기체 번호·기종·정비 상태와 좌석 QR을 관리합니다.' },
    ],
  },
  { group: '승무원', items: [{ to: '/crew', label: '승무원 스케줄', desc: '승무원별 비행 일정과 편성을 봅니다. 막대를 누르면 그 편의 편성을 바꿉니다.' }] },
  { group: '기내 서비스', items: [{ to: '/service-items', label: '서비스 품목 현황', desc: '기내에서 제공하는 음료·편의용품·기내식의 제공 여부(품절·제공 중단)를 관리합니다.' }] },
  {
    group: '관리',
    items: [
      { to: '/staff', label: '직원 목록', desc: '승무원·운영 관리자 계정과 인사 정보를 관리합니다. 비행 일정은 승무원 스케줄에서 봅니다.' },
      { to: '/audit', label: '변경 기록', desc: '누가 언제 무엇을 바꿨는지 최근 200건을 봅니다.' },
    ],
  },
];
const ITEMS = MENU.flatMap((g) => g.items);

export function Layout() {
  const { profile, signOut } = useAuth();
  const { pathname } = useLocation();
  const detail = pathname.match(/^\/flights\/([^/]+)$/);
  const page = ITEMS.find((m) => pathname === m.to || pathname.startsWith(`${m.to}/`));
  const title = detail ? flightLabel(decodeURIComponent(detail[1])) : page?.label ?? '';
  return (
    <div className="flex min-h-full flex-col md:flex-row">
      <aside className="shrink-0 bg-gradient-to-br from-navy-dark to-[#305F83] text-white md:w-[232px]">
        <div className="px-5 pt-6 pb-4 text-[13px] font-extrabold tracking-[0.15em]">
          CABIN CARE <span className="text-gold">✦</span>
          <div className="mt-1 text-[11px] font-bold tracking-[0.2em] text-white/60">OPERATIONS</div>
        </div>
        <nav className="flex flex-wrap gap-1 px-2 pb-3 md:flex-col md:flex-nowrap md:pb-6">
          {MENU.map((g) => (
            <div key={g.group ?? 'top'} className="contents md:block">
              {g.group && <div className="mt-4 hidden px-4 pb-1.5 text-[11px] font-extrabold tracking-[0.15em] text-white/45 md:block">{g.group}</div>}
              {g.items.map((m) => (
                <NavLink
                  key={m.to}
                  to={m.to}
                  className={({ isActive }) =>
                    `relative block rounded-lg px-4 py-2.5 text-sm font-bold transition ${isActive ? 'bg-white/12 text-white before:absolute before:top-2 before:bottom-2 before:left-0 before:w-[3px] before:rounded before:bg-gold' : 'text-white/70 hover:bg-white/8 hover:text-white'}`
                  }
                >
                  {m.label}
                </NavLink>
              ))}
            </div>
          ))}
        </nav>
      </aside>
      <div className="flex min-w-0 flex-1 flex-col">
        <header className="flex items-center justify-between gap-4 border-b border-line bg-white px-6 py-3">
          <div className="min-w-0">
            {detail && (
              <div className="mb-0.5 text-xs font-bold text-muted">
                <Link to="/flights" className="hover:text-navy hover:underline">운항편</Link> › {title}
              </div>
            )}
            <h1 className="text-[21px] leading-tight font-extrabold text-navy">{title}</h1>
            {!detail && page && <p className="mt-0.5 truncate text-[13px] text-muted">{page.desc}</p>}
          </div>
          <div className="flex shrink-0 items-center gap-3 text-sm">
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
