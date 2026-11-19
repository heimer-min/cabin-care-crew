import { useEffect, useMemo, useState, type ReactNode } from 'react';
import { Link, useNavigate } from 'react-router';
import { useQueryClient } from '@tanstack/react-query';
import { useAirports, useAssignments, useCrew, useFlightStats, useFlights, usePending, useRequests, useSales, useSalesTotal, useWarnings } from '../lib/api';
import { warningText } from '../lib/crew';
import { avgMinutes, crewStats, dailyCounts, minutesLabel, overdue, requestTitle, topItems } from '../lib/dashboard';
import { TOTAL_SEATS } from '../lib/shared';
import { addDays, dateLabel, localTime, todayKst, won } from '../lib/time';
import { Badge, Card, Empty } from '../components/ui';
import { DailyColumns, HBars } from '../components/Charts';
import { StatusBadge } from './Flights';

// UI_SPEC 6.11 대시보드 — 30초마다 새로 불러옴, 점검용 편(ZZ…) 제외

const notTest = (flightUid: string) => !flightUid.startsWith('ZZ');

export function DashboardPage() {
  const qc = useQueryClient();
  const navigate = useNavigate();
  const [refreshedAt, setRefreshedAt] = useState(() => new Date());
  const [range, setRange] = useState<7 | 30>(7);
  useEffect(() => {
    const t = setInterval(() => {
      qc.invalidateQueries();
      setRefreshedAt(new Date());
    }, 30_000);
    return () => clearInterval(t);
  }, [qc]);

  const today = todayKst(), tomorrow = addDays(today, 1);
  const statsFrom = addDays(today, -(range - 1));
  const flights = useFlights(today, tomorrow);
  const stats = useFlightStats(today, today);
  const assignments = useAssignments(today, tomorrow);
  const warnings = useWarnings(today, tomorrow);
  const pending = usePending();
  const crew = useCrew();
  const tz = useAirports().data ?? {};
  // 기간 통계용 요청 (한국 날짜 시작 = 전날 15:00Z)
  const sales = useSales(statsFrom, today);
  const salesTotal = useSalesTotal().data;
  const requests = useRequests(new Date(`${statsFrom}T00:00:00+09:00`).toISOString());

  const all = (requests.data ?? []).filter((r) => notTest(r.flight_uid));
  const todayFlights = (flights.data ?? []).filter((f) => f.flight_date === today && notTest(f.flight_no));
  const soonFlights = (flights.data ?? []).filter((f) => notTest(f.flight_no) && f.status === 'scheduled');
  const activeIds = new Set(todayFlights.filter((f) => f.status === 'active').map((f) => f.id));
  const todayReqs = all.filter((r) => r.created_at >= new Date(`${today}T00:00:00+09:00`).toISOString());
  const live = all.filter((r) => activeIds.has(r.flight_uid) && r.status !== 'done');
  const late = overdue(all.filter((r) => activeIds.has(r.flight_uid)), Date.now());

  const byStatus = (s: string) => todayFlights.filter((f) => f.status === s).length;
  const passengers = todayFlights.reduce((n, f) => n + (stats.data?.[f.id] ?? 0), 0);

  const crewByFlight = useMemo(() => {
    const m: Record<string, { n: number; purser?: string }> = {};
    const name = (uid: string) => crew.data?.find((c) => c.user_id === uid)?.display_name;
    for (const a of assignments.data ?? []) {
      const x = (m[a.flight_uid] ??= { n: 0 });
      x.n++;
      if (a.is_purser) x.purser = name(a.user_id);
    }
    return m;
  }, [assignments.data, crew.data]);

  const reqByFlight = useMemo(() => {
    const m: Record<string, Record<string, number>> = {};
    for (const r of todayReqs) ((m[r.flight_uid] ??= {})[r.status] = (m[r.flight_uid]?.[r.status] ?? 0) + 1);
    return m;
  }, [todayReqs]);

  // 확인할 것
  const todo: { text: string; to: string }[] = [
    // 배치 없는 편은 한 줄로 묶음 (시연 데이터에선 많아서 다른 경고를 묻음)
    ...(() => {
      const none = soonFlights.filter((f) => !crewByFlight[f.id]);
      if (!none.length) return [];
      const names = none.slice(0, 3).map((f) => `${f.flight_no} ${dateLabel(f.flight_date)}`).join(', ');
      return [{ text: `승무원 미편성 ${none.length}편 — ${names}${none.length > 3 ? ` 외 ${none.length - 3}편` : ''}`, to: '/crew' }];
    })(),
    ...(warnings.data ?? []).filter((w) => !w.flight_uid || notTest(w.flight_uid)).map((w) => ({ text: warningText(w), to: '/crew' })),
    // 결항편 처리 대기: 편마다 한 줄, 누르면 그 운항편 상세 (v4.7)
    ...(pending.data ?? []).filter((p) => p.pending > 0 && notTest(p.flight_no)).map((p) => ({
      text: `결항 처리 대기 ${p.pending}건 — ${p.flight_no} ${dateLabel(p.flight_date)}`, to: `/flights/${p.flight_uid}`,
    })),
    ...late.map((r) => ({ text: `${r.seat} ${requestTitle(r)} — 접수 후 ${Math.round((Date.now() - Date.parse(r.created_at)) / 60000)}분`, to: r.flight_uid ? `/flights/${r.flight_uid}` : '/flights' })),
  ];

  const daily = dailyCounts(all, statsFrom, today);
  const top = topItems(all);
  const crewRows = crewStats(all);
  const dep = (iso: string | null, ap: string | null) => (iso && ap ? localTime(iso, tz[ap] ?? 'Asia/Seoul') : '-');
  const hhmm = `${String(refreshedAt.getHours()).padStart(2, '0')}:${String(refreshedAt.getMinutes()).padStart(2, '0')}`;

  return (
    <div className="flex flex-col gap-4">
      <div className="flex items-center justify-between">
        <span className="text-sm font-bold text-navy">{dateLabel(today)} 오늘</span>
        <span className="text-xs text-muted">30초마다 갱신 · 마지막 {hhmm}</span>
      </div>

      <div className="grid grid-cols-2 gap-3 md:grid-cols-3 xl:grid-cols-5">
        <Tile label="오늘 운항편" value={`${todayFlights.length}편`} sub={`예정 ${byStatus('scheduled')} · 운항 중 ${byStatus('active')} · 종료 ${byStatus('closed')} · 결항 ${byStatus('cancelled')}`} />
        <Tile label="오늘 탑승객" value={`${passengers}명`} sub="오늘 편의 확정 예약" />
        <Tile label="진행 중 요청" value={`${live.length}건`} sub={late.length ? undefined : '운항 중 편의 접수됨 + 준비 중'}>
          {late.length > 0 && <div className="mt-1"><Badge tone="orange">10분 넘음 {late.length}건</Badge></div>}
        </Tile>
        <Tile label="오늘 요청" value={`${todayReqs.length}건`} />
        <Tile label="평균 처리 시간" value={minutesLabel(avgMinutes(todayReqs))} sub="오늘 완료된 요청의 접수 → 완료" />
      </div>

      <Card className={`px-4 py-3 ${todo.length ? 'border-[#F2C98A]' : ''}`}>
        <div className="mb-2 text-sm font-extrabold text-navy">확인할 것</div>
        {todo.length === 0 ? (
          <p className="text-sm font-bold text-[#21653F]">✓ 확인할 것이 없습니다</p>
        ) : (
          <ul className="-mx-2 flex flex-col text-sm">
            {/* 줄 전체가 링크: 문구 바로 옆 '바로가기 ›'로 누를 수 있음을 알림 (v4.7) */}
            {todo.slice(0, 12).map((t, i) => (
              <li key={i}>
                <Link to={t.to} className="group flex items-center gap-2 rounded-lg px-2 py-1.5 hover:bg-[#FFF8EC]">
                  <span aria-hidden>⚠️</span>
                  <span className="text-[#A35F00] group-hover:underline">{t.text}</span>
                  <span className="shrink-0 text-xs font-bold text-blue">바로가기 ›</span>
                </Link>
              </li>
            ))}
            {todo.length > 12 && <li className="text-xs text-muted">그 밖 {todo.length - 12}건</li>}
          </ul>
        )}
      </Card>

      <Card className="overflow-x-auto">
        <div className="px-4 pt-3 text-sm font-extrabold text-navy">오늘 운항편</div>
        <table className="mt-2 w-full min-w-[860px] text-sm [&_td]:whitespace-nowrap">
          <thead>
            <tr className="bg-panel text-left text-xs font-extrabold text-muted">
              {['출발', '편명', '구간', '기체', '상태', '예약', '승무원', '요청'].map((h) => <th key={h} className="px-4 py-2">{h}</th>)}
            </tr>
          </thead>
          <tbody>
            {todayFlights.map((f) => {
              const c = crewByFlight[f.id];
              const q = reqByFlight[f.id];
              return (
                <tr key={f.id} onClick={() => navigate(`/flights/${f.id}`)} className="h-11 cursor-pointer border-t border-line hover:bg-panel">
                  <td className="num px-4">{dep(f.dep_time, f.origin)}</td>
                  <td className="px-4 font-extrabold text-navy">{f.flight_no}</td>
                  <td className="px-4">{f.origin ? `${f.origin}→${f.destination}` : '-'}</td>
                  <td className="num px-4">{f.tail_no}</td>
                  <td className="px-4"><StatusBadge f={f} /></td>
                  <td className="num px-4">{stats.data?.[f.id] ?? 0} / {TOTAL_SEATS}</td>
                  <td className="px-4">{c ? `${c.n}명${c.purser ? ` · ★ ${c.purser}` : ''}` : f.status === 'scheduled' || f.status === 'active' ? <Badge tone="orange">미편성</Badge> : '-'}</td>
                  <td className="num px-4 text-xs">{f.status === 'active' || f.status === 'closed' ? `접수 ${q?.pending ?? 0} · 준비 ${q?.in_progress ?? 0} · 완료 ${q?.done ?? 0}` : '-'}</td>
                </tr>
              );
            })}
          </tbody>
        </table>
        {!flights.isLoading && todayFlights.length === 0 && <Empty>오늘 운항편이 없습니다.</Empty>}
      </Card>

      <SalesSection rows={sales.data ?? []} total={salesTotal} from={statsFrom} today={today} range={range} setRange={setRange} />

      <div className="flex items-center gap-2">
        <span className="text-sm font-extrabold text-navy">기내 서비스 통계</span>
        {([7, 30] as const).map((n) => (
          <button key={n} type="button" onClick={() => setRange(n)}
            className={`rounded-full border px-3 py-1 text-xs font-bold ${range === n ? 'border-blue bg-[#EAF3FA] text-navy' : 'border-line text-muted'}`}>
            최근 {n}일
          </button>
        ))}
      </div>
      {all.length === 0 && !requests.isLoading ? (
        <Card><Empty>이 기간에 요청이 없습니다.</Empty></Card>
      ) : (
        <div className="grid gap-4 lg:grid-cols-3">
          <Section title="날짜별 요청 수"><DailyColumns data={daily} /></Section>
          <Section title="많이 요청한 품목">
            <HBars data={top.items.map((t) => ({ label: t.item, value: t.count }))} />
            {top.restKinds > 0 && <p className="mt-2 text-xs text-muted">그 밖 {top.restKinds}개 품목 · {top.restCount}건</p>}
          </Section>
          <Section title="승무원별 처리">
            {crewRows.length === 0 ? <p className="text-sm text-muted">완료된 요청이 없습니다.</p> : (
              <table className="w-full text-sm">
                <thead><tr className="text-left text-xs text-muted"><th className="py-1">이름</th><th className="py-1 text-right">완료</th><th className="py-1 text-right">평균 처리</th></tr></thead>
                <tbody>
                  {crewRows.map((c) => (
                    <tr key={c.name} className="border-t border-line"><td className="py-1.5">{c.name}</td><td className="num py-1.5 text-right font-bold">{c.done}건</td><td className="num py-1.5 text-right">{minutesLabel(c.avg)}</td></tr>
                  ))}
                </tbody>
              </table>
            )}
          </Section>
        </div>
      )}
    </div>
  );
}

// 매출 (UI_SPEC 6.11, v4.9): 확정 예약 금액 — 구매한 날(한국) 기준, 점검용 편 제외
function SalesSection({ rows, total, from, today, range, setRange }: {
  rows: { day: string; cabin: 'business' | 'economy'; tickets: number; revenue: number }[];
  total?: { tickets: number; revenue: number; business: number; economy: number; cancelled: number };
  from: string; today: string; range: 7 | 30; setRange: (n: 7 | 30) => void;
}) {
  const sum = (f: (r: (typeof rows)[number]) => boolean) => rows.filter(f).reduce((n, r) => n + Number(r.revenue), 0);
  const cnt = (f: (r: (typeof rows)[number]) => boolean) => rows.filter(f).reduce((n, r) => n + r.tickets, 0);
  const todayRev = sum((r) => r.day === today);
  const periodRev = sum(() => true);
  const daily: { date: string; count: number }[] = [];
  for (let d = from; d <= today; d = addDays(d, 1)) daily.push({ date: d, count: sum((r) => r.day === d) });
  const biz = Number(total?.business ?? 0), eco = Number(total?.economy ?? 0);
  const bizPct = biz + eco > 0 ? Math.round((biz / (biz + eco)) * 100) : 0;
  return (
    <>
      <div className="flex items-center gap-2">
        <span className="text-sm font-extrabold text-navy">매출</span>
        {([7, 30] as const).map((n) => (
          <button key={n} type="button" onClick={() => setRange(n)}
            className={`rounded-full border px-3 py-1 text-xs font-bold ${range === n ? 'border-blue bg-[#EAF3FA] text-navy' : 'border-line text-muted'}`}>
            최근 {n}일
          </button>
        ))}
        <span className="ml-auto text-xs text-muted">확정 예약 금액 · 구매한 날 기준 · 점검용 편 제외 (시연 결제)</span>
      </div>
      <div className="grid gap-3 md:grid-cols-2 xl:grid-cols-4">
        <Tile label="총 매출 (누적)" value={won(Number(total?.revenue ?? 0))} sub={`확정 ${total?.tickets ?? 0}장 · 취소 ${total?.cancelled ?? 0}장`} />
        <Tile label="오늘 판매" value={won(todayRev)} sub={`${cnt((r) => r.day === today)}장`} />
        <Tile label={`최근 ${range}일 판매`} value={won(periodRev)} sub={`${cnt(() => true)}장 · 하루 평균 ${won(Math.round(periodRev / range))}`} />
        <Card className="px-4 py-3">
          <div className="text-xs font-extrabold text-muted">좌석 등급별 (누적)</div>
          <div className="mt-2 flex h-2.5 overflow-hidden rounded-full bg-line" aria-hidden>
            <div className="bg-gold" style={{ width: `${bizPct}%` }} />
            <div className="bg-chart" style={{ width: `${100 - bizPct}%` }} />
          </div>
          <div className="mt-2 grid grid-cols-2 gap-1 text-xs">
            <span><span className="mr-1 inline-block h-2 w-2 rounded-full bg-gold" />비즈니스 <b className="num">{won(biz)}</b> <span className="text-muted">{bizPct}%</span></span>
            <span><span className="mr-1 inline-block h-2 w-2 rounded-full bg-chart" />일반석 <b className="num">{won(eco)}</b> <span className="text-muted">{100 - bizPct}%</span></span>
          </div>
        </Card>
      </div>
      <Section title={`날짜별 판매 금액 (최근 ${range}일)`}>
        <DailyColumns data={daily} fmt={won} axis={(n) => (n >= 10000 ? `${Math.round(n / 10000)}만` : String(n))} />
      </Section>
    </>
  );
}

function Tile({ label, value, sub, children }: { label: string; value: string; sub?: string; children?: ReactNode }) {
  return (
    <Card className="px-4 py-3">
      <div className="text-xs font-extrabold text-muted">{label}</div>
      <div className="num mt-1 text-2xl font-extrabold text-navy">{value}</div>
      {sub && <div className="mt-0.5 text-[11px] text-muted">{sub}</div>}
      {children}
    </Card>
  );
}

function Section({ title, children }: { title: string; children: ReactNode }) {
  return (
    <Card className="px-4 py-3">
      <div className="mb-3 text-sm font-bold text-ink">{title}</div>
      {children}
    </Card>
  );
}
