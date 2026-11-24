import { useState } from 'react';
import { Link, NavLink, Outlet, useLocation, useNavigate } from 'react-router';
import { useIsFetching, useQueryClient } from '@tanstack/react-query';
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
  { group: '승무원', items: [{ to: '/crew', label: '승무원 스케줄', desc: '승무원별 비행 일정과 편성을 봅니다. 막대를 누르면 그 운항편 상세로, 편성 필요 목록의 편을 누르면 편성 창이 열립니다.' }] },
  { group: '기내 서비스', items: [{ to: '/service-items', label: '서비스 품목 현황', desc: '기내에서 제공하는 음료·편의용품·기내식의 제공 여부(품절·제공 중단)를 관리합니다.' }] },
  {
    group: '관리',
    items: [
      { to: '/staff', label: '직원 목록', desc: '승무원·운영 관리자 계정과 인사 정보를 관리합니다. 이름을 누르면 비행·요청 처리 기록을 봅니다.' },
      { to: '/members', label: '회원 목록', desc: '고객 앱 회원(승객)의 계정과 예약·기내 요청 내역을 봅니다.' },
      { to: '/audit', label: '변경 기록', desc: '누가 언제 무엇을 바꿨는지 최근 200건을 봅니다.' },
      { to: '/ai-usage', label: 'AI 사용량', desc: 'AI 도우미가 외부 API(Google·카카오·날씨·뉴스)를 언제 얼마나 썼는지 보고, 하루 상한을 바꿉니다.' },
    ],
  },
];
const ITEMS = MENU.flatMap((g) => g.items);

export function Layout() {
  const { profile, signOut } = useAuth();
  const { pathname } = useLocation();
  const flightDetail = pathname.match(/^\/flights\/([^/]+)$/);
  const memberDetail = /^\/members\/[^/]+$/.test(pathname);
  const staffDetail = /^\/staff\/[^/]+$/.test(pathname);
  const detail = flightDetail || memberDetail || staffDetail;
  const parent = memberDetail ? { to: '/members', label: '회원 목록' } : staffDetail ? { to: '/staff', label: '직원 목록' } : { to: '/flights', label: '운항편' };
  const page = ITEMS.find((m) => pathname === m.to || pathname.startsWith(`${m.to}/`));
  const title = flightDetail ? flightLabel(decodeURIComponent(flightDetail[1])) : memberDetail ? '회원 상세' : staffDetail ? '직원 상세' : page?.label ?? '';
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
          <BackButton fallback={detail ? parent.to : '/dashboard'} />
          <div className="min-w-0 flex-1">
            {detail && (
              <div className="mb-0.5 text-xs font-bold text-muted">
                <Link to={parent.to} className="hover:text-navy hover:underline">{parent.label}</Link> › {title}
              </div>
            )}
            <h1 className="text-[21px] leading-tight font-extrabold text-navy">{title}</h1>
            {!detail && page && <p className="mt-0.5 truncate text-[13px] text-muted">{page.desc}</p>}
          </div>
          <div className="flex shrink-0 items-center gap-3 text-sm">
            <RefreshButton />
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

/** 뒤로 (v4.9): 이 사이트 안에서 온 곳으로, 처음 연 화면이면 상위 화면으로 */
function BackButton({ fallback }: { fallback: string }) {
  const navigate = useNavigate();
  const { key } = useLocation();
  const canGoBack = key !== 'default' && window.history.length > 1;
  return (
    <button type="button" onClick={() => (canGoBack ? navigate(-1) : navigate(fallback))} title="뒤로" aria-label="뒤로"
      className="flex h-9 w-9 shrink-0 items-center justify-center rounded-full border border-line text-lg font-bold text-navy hover:bg-panel">
      ←
    </button>
  );
}

/** 새로고침 (v4.9): 화면의 데이터를 서버에서 다시 받음. 받는 중이면 빙글 + 마지막 시각 */
function RefreshButton() {
  const qc = useQueryClient();
  const busy = useIsFetching() > 0;
  const [at, setAt] = useState(() => new Date());
  const hhmm = `${String(at.getHours()).padStart(2, '0')}:${String(at.getMinutes()).padStart(2, '0')}`;
  return (
    <button type="button" onClick={async () => { await qc.invalidateQueries(); setAt(new Date()); }} title={`새로고침 · 마지막 ${hhmm}`}
      className="inline-flex h-9 items-center gap-1.5 rounded-[10px] border border-[#BFD3E6] bg-[#EAF3FA] px-3 text-sm font-bold text-navy hover:bg-[#DCEBF7]">
      <span className={`inline-block text-base leading-none ${busy ? 'animate-spin' : ''}`} aria-hidden>↻</span>
      새로고침
      <span className="num text-xs font-semibold text-muted">{hhmm}</span>
    </button>
  );
}
