import { useEffect, useMemo, useRef, useState } from 'react';
import { useNavigate } from 'react-router';
import { useAirports, useAssignments, useCrew, useFlights, useWarnings } from '../lib/api';
import { STATUS_LABEL, STATUS_TONE, warningText } from '../lib/crew';
import { barLabel, barPos, nowPos, tickHours } from '../lib/gantt';
import { addDays, dateLabel, durationLabel, localTime, minutesBetween, todayKst } from '../lib/time';
import type { Assignment, CrewProfile, CrewRank, Flight } from '../lib/types';
import { zoneLabel } from '../lib/zones';
import { Badge, Button, Card, Dialog, Empty, inputClass } from '../components/ui';
import { FlightCrewDialog } from '../components/FlightCrewDialog';

// UI_SPEC 6.8 승무원 스케줄 — 업계 로스터 화면처럼 승무원 = 줄, 시간 = 가로(한국 시각), 편 = 막대

const MONTH_LIMIT = 90 * 60;
const BAR: Record<string, string> = {
  scheduled: 'border-[#BFD7EE] bg-[#E3EFFA] text-[#215A8C]',
  active: 'border-[#BFE3CC] bg-[#E4F4EA] text-[#21653F]',
  closed: 'border-line bg-[#EEF1F4] text-muted',
  cancelled: 'border-[#F3C7C7] bg-[#FDECEC] text-danger line-through',
};
const MIN_DAY_PX: Record<number, number> = { 1: 900, 3: 300, 7: 132 };
const isTest = (no: string) => no.startsWith('ZZ');
const LEFT = 220;

export function CrewRosterPage() {
  const today = todayKst();
  const navigate = useNavigate();
  const [start, setStart] = useState(today);
  const [days, setDays] = useState<1 | 3 | 7>(1); // 처음엔 오늘 하루 (v4.8)
  const [search, setSearch] = useState('');
  const [rank, setRank] = useState<'all' | CrewRank>('all');
  const [status, setStatus] = useState<'all' | 'active' | 'off'>('all');
  const [showTest, setShowTest] = useState(false);
  const [showWarn, setShowWarn] = useState(false);
  const [showAllOpen, setShowAllOpen] = useState(false);
  const [folded, setFolded] = useState<Record<string, boolean>>({});
  const [openFlight, setOpenFlight] = useState<Flight | null>(null);
  const [person, setPerson] = useState<CrewProfile | null>(null);
  const [tip, setTip] = useState<{ x: number; y: number; text: string } | null>(null);

  const end = addDays(start, days - 1);
  const dayList = Array.from({ length: days }, (_, i) => addDays(start, i));
  const crew = useCrew();
  // 앞날 밤 출발해 자정을 넘는 편도 보이게 하루 앞부터
  const assignments = useAssignments(addDays(start, -1), end);
  const flights = useFlights(start, end);
  const warnings = useWarnings(start, end);
  const monthStart = `${today.slice(0, 7)}-01`;
  const month = useAssignments(monthStart, addDays(monthStart, 31));
  const tz = useAirports().data ?? {};

  // 타임라인 폭 (막대 글자를 폭에 맞추려고)
  const tlRef = useRef<HTMLDivElement>(null);
  const [tlWidth, setTlWidth] = useState(days * MIN_DAY_PX[days]);
  useEffect(() => {
    const el = tlRef.current;
    if (!el) return;
    const ro = new ResizeObserver(() => setTlWidth(el.clientWidth));
    ro.observe(el);
    return () => ro.disconnect();
  }, []);

  const win = { start, days };
  const showFlight = (f: Flight) => showTest || !isTest(f.flight_no);
  const warnFlights = useMemo(() => new Set((warnings.data ?? []).map((w) => w.flight_uid).filter(Boolean)), [warnings.data]);

  const byCrew = useMemo(() => {
    const m: Record<string, Assignment[]> = {};
    for (const a of assignments.data ?? []) if (showFlight(a.flight)) (m[a.user_id] ??= []).push(a);
    return m;
  }, [assignments.data, showTest]); // eslint-disable-line react-hooks/exhaustive-deps

  const minutes = useMemo(() => {
    const m: Record<string, number> = {};
    for (const a of month.data ?? []) {
      const f = a.flight;
      if (f.status === 'cancelled' || !f.dep_time || !f.arr_time || f.flight_date.slice(0, 7) !== today.slice(0, 7)) continue;
      m[a.user_id] = (m[a.user_id] ?? 0) + minutesBetween(f.dep_time, f.arr_time);
    }
    return m;
  }, [month.data, today]);

  // 편성 필요(오픈 편): 이 기간 예정·운항 중인데 아무도 없거나 사무장이 없는 편
  const openFlights = useMemo(() => {
    const count: Record<string, { n: number; purser: boolean }> = {};
    for (const a of assignments.data ?? []) {
      const c = (count[a.flight_uid] ??= { n: 0, purser: false });
      c.n++;
      if (a.is_purser) c.purser = true;
    }
    return (flights.data ?? [])
      .filter((f) => showFlight(f) && (f.status === 'scheduled' || f.status === 'active') && !(count[f.id]?.purser))
      .map((f) => ({ f, none: !count[f.id] }));
  }, [flights.data, assignments.data, showTest]); // eslint-disable-line react-hooks/exhaustive-deps

  const groups = useMemo(() => {
    const q = search.trim().toUpperCase();
    const list = (crew.data ?? []).filter((c) =>
      (rank === 'all' || c.rank === rank) &&
      (status === 'all' || (status === 'active' ? c.status === 'active' : c.status !== 'active')) &&
      (!q || c.display_name.toUpperCase().includes(q) || c.crew_id.toUpperCase().includes(q) || (byCrew[c.user_id] ?? []).some((a) => a.flight.flight_no.includes(q))),
    );
    return [
      { key: 'purser', label: '사무장', rows: list.filter((c) => c.rank === 'purser') },
      { key: 'crew', label: '승무원', rows: list.filter((c) => c.rank !== 'purser') },
    ].filter((g) => g.rows.length);
  }, [crew.data, search, rank, status, byCrew]);
  const shownCount = groups.reduce((n, g) => n + g.rows.length, 0);

  const nWarn = warnings.data?.length ?? 0;
  const now = nowPos(win);
  const dep = (f: Flight) => (f.dep_time && f.origin ? localTime(f.dep_time, tz[f.origin] ?? 'Asia/Seoul') : '');
  const kst = (iso: string | null) => (iso ? localTime(iso, 'Asia/Seoul') : '');
  const tipText = (a: Assignment) => {
    const f = a.flight;
    return `${f.flight_no} ${f.origin ?? ''}→${f.destination ?? ''} · ${dateLabel(f.flight_date)} ${kst(f.dep_time)}–${kst(f.arr_time)} (한국 시각) · ${f.tail_no}${a.is_purser ? ' · 사무장' : ''} · ${zoneLabel(a.zone_from, a.zone_to)}`;
  };
  const openList = showAllOpen ? openFlights : openFlights.slice(0, 6);
  const minWidth = days * MIN_DAY_PX[days];

  return (
    <div className="flex flex-col gap-4">
      <div className="flex flex-wrap items-center gap-2">
        <Button aria-label="이전" onClick={() => setStart(addDays(start, -days))}>◀</Button>
        <Button onClick={() => setStart(today)}>오늘</Button>
        <Button aria-label="다음" onClick={() => setStart(addDays(start, days))}>▶</Button>
        <span className="num px-1 text-sm font-extrabold text-navy">{days === 1 ? dateLabel(start) : `${dateLabel(start)} ~ ${dateLabel(end)}`}</span>
        <div className="ml-2 inline-flex overflow-hidden rounded-[10px] border border-line bg-white" role="group" aria-label="보기">
          {([1, 3, 7] as const).map((d) => (
            <button key={d} type="button" onClick={() => setDays(d)} aria-pressed={days === d}
              className={`h-9 px-3.5 text-sm font-bold ${days === d ? 'bg-navy text-white' : 'text-navy hover:bg-panel'}`}>{d}일</button>
          ))}
        </div>
        <input className={`${inputClass} w-48`} value={search} onChange={(e) => setSearch(e.target.value)} placeholder="이름·아이디·편명 검색" aria-label="검색" />
        <select className={inputClass} value={rank} onChange={(e) => setRank(e.target.value as typeof rank)} aria-label="직급">
          <option value="all">직급 전체</option><option value="purser">사무장</option><option value="crew">승무원</option>
        </select>
        <select className={inputClass} value={status} onChange={(e) => setStatus(e.target.value as typeof status)} aria-label="상태">
          <option value="all">상태 전체</option><option value="active">근무</option><option value="off">휴가·병가</option>
        </select>
        <label className="flex items-center gap-2 text-sm font-bold text-muted">
          <input type="checkbox" checked={showTest} onChange={(e) => setShowTest(e.target.checked)} /> 점검용 편 보기
        </label>
        <button type="button" onClick={() => setShowWarn((v) => !v)} className="ml-auto">
          {nWarn ? <Badge tone="orange">경고 {nWarn}건 {showWarn ? '▴' : '▾'}</Badge> : <Badge tone="green">경고 없음</Badge>}
        </button>
      </div>

      {showWarn && nWarn > 0 && (
        <Card className="px-4 py-3">
          <ul className="flex flex-col gap-1.5 text-sm">
            {warnings.data!.map((w, i) => <li key={i} className="text-[#A35F00]">⚠️ {warningText(w)}</li>)}
          </ul>
          <p className="mt-2 text-xs text-muted">경고는 막지 않고 알려 주기만 합니다.</p>
        </Card>
      )}

      {openFlights.length > 0 && (
        <Card className="border-[#F5C98A] px-4 py-3">
          <div className="flex items-center gap-2 text-sm font-extrabold text-[#A35F00]">편성 필요 {openFlights.length}편
            <span className="text-xs font-bold text-muted">승무원이 없거나 사무장이 없는 예정·운항 중 편</span>
          </div>
          <div className="mt-2 flex flex-wrap gap-2">
            {openList.map(({ f, none }) => (
              <button key={f.id} type="button" onClick={() => setOpenFlight(f)}
                className="num rounded-lg border border-line bg-white px-2.5 py-1 text-xs font-bold text-navy hover:border-blue hover:bg-panel">
                {dateLabel(f.flight_date)} {f.flight_no} {dep(f)} · <span className="text-[#A35F00]">{none ? '미편성' : '사무장 없음'}</span>
              </button>
            ))}
            {openFlights.length > 6 && (
              <button type="button" className="text-xs font-bold text-blue hover:underline" onClick={() => setShowAllOpen((v) => !v)}>
                {showAllOpen ? '접기' : `${openFlights.length - 6}편 더 보기`}
              </button>
            )}
          </div>
        </Card>
      )}

      <Card className="relative max-h-[calc(100vh-260px)] min-h-[320px] overflow-auto">
        <div style={{ minWidth: LEFT + minWidth }}>
          {/* 머리글 (위에 고정) */}
          <div className="sticky top-0 z-20 flex border-b border-line bg-panel">
            <div className="sticky left-0 z-30 shrink-0 border-r border-line bg-panel px-3 py-2 text-xs font-extrabold text-muted" style={{ width: LEFT }}>
              <div>승무원 <span className="font-bold">· 이번 달 비행</span></div>
              <div className="text-[10px] font-bold text-muted/80">이름을 누르면 정보</div>
            </div>
            <div ref={tlRef} className="relative flex flex-1">
              {dayList.map((d) => (
                <div key={d} className="relative flex-1 border-r border-line last:border-r-0">
                  <div className={`px-2 pt-2 text-xs font-extrabold ${d === today ? 'text-navy' : 'text-muted'}`}>{dateLabel(d)}{d === today ? ' · 오늘' : ''}</div>
                  <div className="relative h-5">
                    {tickHours(days).map((h) => (
                      <span key={h} className="num absolute -translate-x-1/2 text-[10px] text-muted" style={{ left: `${(h / 24) * 100}%` }}>{String(h).padStart(2, '0')}</span>
                    ))}
                  </div>
                </div>
              ))}
            </div>
          </div>

          {groups.map((g) => (
            <div key={g.key}>
              <button type="button" onClick={() => setFolded((x) => ({ ...x, [g.key]: !x[g.key] }))}
                className="sticky left-0 flex w-full items-center gap-2 border-b border-line bg-white px-3 py-1.5 text-left text-xs font-extrabold text-muted hover:bg-panel">
                {folded[g.key] ? '▸' : '▾'} {g.label} · {g.rows.length}명
              </button>
              {!folded[g.key] && g.rows.map((c) => {
                const min = minutes[c.user_id] ?? 0;
                return (
                  <div key={c.user_id} className={`flex h-11 border-b border-line ${c.status !== 'active' ? 'opacity-55' : ''}`}>
                    <button type="button" onClick={() => setPerson(c)} title="승무원 정보 보기" aria-label={`${c.display_name} 승무원 정보 보기`}
                      className="group sticky left-0 z-10 flex shrink-0 cursor-pointer items-center gap-2 border-r border-line bg-white px-3 text-left hover:bg-panel" style={{ width: LEFT }}>
                      <span className="min-w-0 flex-1">
                        <span className="block truncate text-sm font-extrabold text-navy underline-offset-2 group-hover:underline">{c.display_name}
                          {c.status !== 'active' && <> <Badge tone={STATUS_TONE[c.status]}>{STATUS_LABEL[c.status]}</Badge></>}
                        </span>
                        <span className="block text-[11px] text-muted">{c.crew_id}{c.rank === 'purser' ? ' · 사무장' : ''}</span>
                      </span>
                      <span className={`num text-xs ${min > MONTH_LIMIT ? 'font-extrabold text-warn' : 'text-muted'}`} title={`이번 달 비행 ${min ? durationLabel(min) : '없음'}`}>{min ? `${Math.floor(min / 60)}:${String(min % 60).padStart(2, '0')}` : '-'}</span>
                      <span aria-hidden className="text-base leading-none font-bold text-line transition group-hover:translate-x-0.5 group-hover:text-navy">›</span>
                    </button>
                    <div className="relative flex-1">
                      {/* 날짜·눈금 선 */}
                      {dayList.map((d, i) => (
                        <div key={d} className={`absolute top-0 bottom-0 border-r border-line ${d === today ? 'bg-[#F7FAFD]' : ''}`} style={{ left: `${(i / days) * 100}%`, width: `${100 / days}%` }}>
                          {tickHours(days).map((h) => <span key={h} className="absolute top-0 bottom-0 border-l border-dashed border-[#EEF2F6]" style={{ left: `${(h / 24) * 100}%` }} />)}
                        </div>
                      ))}
                      {now != null && <span className="absolute top-0 bottom-0 z-[5] w-px bg-danger" style={{ left: `${now}%` }} />}
                      {(byCrew[c.user_id] ?? []).map((a) => {
                        const f = a.flight;
                        if (!f.dep_time || !f.arr_time) return null;
                        const p = barPos(win, f.dep_time, f.arr_time);
                        if (!p) return null;
                        const px = (p.width / 100) * tlWidth;
                        return (
                          <button key={a.id} type="button" onClick={() => navigate(`/flights/${f.id}`)} // 막대 → 운항편 상세 (v4.8)
                            onMouseMove={(e) => setTip({ x: e.clientX, y: e.clientY, text: tipText(a) })} onMouseLeave={() => setTip(null)}
                            aria-label={tipText(a)}
                            className={`absolute top-[9px] z-[6] h-[26px] overflow-hidden rounded-md border px-1.5 text-left text-[11px] leading-[24px] font-bold whitespace-nowrap hover:brightness-95 ${BAR[f.status]} ${warnFlights.has(a.flight_uid) ? 'outline-2 outline-warn' : ''}`}
                            style={{ left: `${p.left}%`, width: `max(6px, ${p.width}%)` }}>
                            {barLabel(px, f.flight_no, zoneLabel(a.zone_from, a.zone_to), a.is_purser)}
                          </button>
                        );
                      })}
                    </div>
                  </div>
                );
              })}
            </div>
          ))}
        </div>
        {crew.isLoading && <Empty>불러오는 중…</Empty>}
        {!crew.isLoading && shownCount === 0 && <Empty>조건에 맞는 승무원이 없습니다.</Empty>}
      </Card>
      <div className="-mt-2 flex justify-between text-xs text-muted">
        <span>{crew.data?.length ?? 0}명 중 {shownCount}명 표시 · 시각은 한국 시각 · 빨간 선은 지금</span>
        <span>★ 사무장 · 막대 색: 예정 파랑 · 운항 중 초록 · 종료 회색 · 주황 테두리는 경고</span>
      </div>

      {tip && (
        <div className="pointer-events-none fixed z-50 max-w-sm rounded-lg bg-navy px-3 py-2 text-xs font-bold text-white shadow-lg" style={{ left: tip.x + 12, top: tip.y + 14 }}>
          {tip.text}
        </div>
      )}
      {openFlight && <FlightCrewDialog flight={openFlight} onClose={() => setOpenFlight(null)} />}
      {person && <CrewDialog crew={person} onClose={() => setPerson(null)} minutes={minutes[person.user_id] ?? 0} />}
    </div>
  );
}

/** 승무원 정보 (이름 누르기, v4.6부터 보기 전용) — 수정은 직원 목록 한 곳에서 */
function CrewDialog({ crew: c, minutes, onClose }: { crew: CrewProfile; minutes: number; onClose: () => void }) {
  const navigate = useNavigate();
  const today = todayKst();
  const upcoming = useAssignments(today, addDays(today, 14));
  const tz = useAirports().data ?? {};
  const mine = (upcoming.data ?? [])
    .filter((a) => a.user_id === c.user_id && ['scheduled', 'active'].includes(a.flight.status) && (a.flight.arr_time ?? '') > new Date().toISOString())
    .sort((a, b) => (a.flight.dep_time ?? '').localeCompare(b.flight.dep_time ?? ''));
  const dep = (f: Flight) => (f.dep_time && f.origin ? localTime(f.dep_time, tz[f.origin] ?? 'Asia/Seoul') : '');

  return (
    <Dialog open title={`${c.display_name} (${c.crew_id})`} onClose={onClose} width={520}
      footer={<><Button onClick={() => navigate(`/staff?edit=${c.crew_id}`)}>직원 목록에서 수정</Button><Button variant="primary" onClick={onClose}>닫기</Button></>}>
      <div className="mb-4 grid grid-cols-2 gap-3">
        <div className="rounded-xl bg-panel px-3 py-2">
          <div className="text-xs font-extrabold text-muted">이번 달 비행</div>
          <div className={`num font-extrabold ${minutes > MONTH_LIMIT ? 'text-warn' : 'text-navy'}`}>{minutes ? durationLabel(minutes) : '없음'}</div>
        </div>
        <div className="rounded-xl bg-panel px-3 py-2">
          <div className="text-xs font-extrabold text-muted">다음 비행</div>
          <div className="num font-extrabold text-navy">{mine[0] ? `${mine[0].flight.flight_no} ${dateLabel(mine[0].flight.flight_date)} ${dep(mine[0].flight)}` : '없음'}</div>
        </div>
      </div>
      <dl className="grid grid-cols-[88px_1fr] gap-y-2 text-sm">
        <dt className="font-bold text-muted">직급</dt><dd>{c.rank === 'purser' ? <Badge tone="gold">사무장</Badge> : '승무원'}</dd>
        <dt className="font-bold text-muted">근무 상태</dt><dd><Badge tone={STATUS_TONE[c.status]}>{STATUS_LABEL[c.status]}</Badge></dd>
        <dt className="font-bold text-muted">자격 기종</dt><dd>{c.qualified_models.length ? c.qualified_models.join(', ') : '모든 기종'}</dd>
      </dl>
      <div className="mt-4">
        <div className="mb-1 text-xs font-extrabold text-muted">다가오는 비행 (14일)</div>
        {mine.length === 0 ? <p className="text-sm text-muted">없음</p> : (
          <ul className="flex flex-col gap-1 text-sm">
            {mine.map((a) => (
              <li key={a.id} className="num">
                {dateLabel(a.flight.flight_date)} <b className="text-navy">{a.flight.flight_no}</b> {dep(a.flight)} {a.flight.origin}→{a.flight.destination}
                <span className="text-muted"> · {a.is_purser ? '★ · ' : ''}{zoneLabel(a.zone_from, a.zone_to)}</span>
              </li>
            ))}
          </ul>
        )}
      </div>
    </Dialog>
  );
}
