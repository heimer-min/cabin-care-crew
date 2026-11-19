import { useEffect, useMemo, useRef, useState } from 'react';
import { useAircraft, useAirports, useAssignments, useCrew, useFlights, useOps, useWarnings } from '../lib/api';
import { STATUS_LABEL, STATUS_TONE, warningText } from '../lib/crew';
import { errorText } from '../lib/errors';
import { barLabel, barPos, nowPos, tickHours } from '../lib/gantt';
import { addDays, dateLabel, durationLabel, localTime, minutesBetween, todayKst } from '../lib/time';
import type { Assignment, CrewProfile, CrewRank, CrewStatus, Flight } from '../lib/types';
import { zoneLabel } from '../lib/zones';
import { Badge, Button, Card, Dialog, Empty, Field, inputClass, useToast } from '../components/ui';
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
  const [start, setStart] = useState(today);
  const [days, setDays] = useState<1 | 3 | 7>(7);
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
              승무원 <span className="font-bold">· 이번 달 비행</span>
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
                    <button type="button" onClick={() => setPerson(c)}
                      className="sticky left-0 z-10 flex shrink-0 items-center gap-2 border-r border-line bg-white px-3 text-left hover:bg-panel" style={{ width: LEFT }}>
                      <span className="min-w-0 flex-1">
                        <span className="block truncate text-sm font-extrabold text-navy">{c.display_name}
                          {c.status !== 'active' && <> <Badge tone={STATUS_TONE[c.status]}>{STATUS_LABEL[c.status]}</Badge></>}
                        </span>
                        <span className="block text-[11px] text-muted">{c.crew_id}{c.rank === 'purser' ? ' · 사무장' : ''}</span>
                      </span>
                      <span className={`num text-xs ${min > MONTH_LIMIT ? 'font-extrabold text-warn' : 'text-muted'}`} title={`이번 달 비행 ${min ? durationLabel(min) : '없음'}`}>{min ? `${Math.floor(min / 60)}:${String(min % 60).padStart(2, '0')}` : '-'}</span>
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
                          <button key={a.id} type="button" onClick={() => setOpenFlight(f)}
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

/** 승무원 정보 대화상자 (이름 누르기): 요약 + 수정 + 다가오는 비행 */
function CrewDialog({ crew: c, minutes, onClose }: { crew: CrewProfile; minutes: number; onClose: () => void }) {
  const [v, setV] = useState({ display_name: c.display_name, rank: c.rank, status: c.status, qualified_models: c.qualified_models });
  const models = [...new Set((useAircraft().data ?? []).map((a) => a.model).filter((m): m is string => !!m))].sort();
  const today = todayKst();
  const upcoming = useAssignments(today, addDays(today, 14));
  const tz = useAirports().data ?? {};
  const ops = useOps();
  const toast = useToast();
  const ok = v.display_name.trim().length >= 1 && v.display_name.trim().length <= 30;
  const toggle = (m: string) => setV((x) => ({ ...x, qualified_models: x.qualified_models.includes(m) ? x.qualified_models.filter((y) => y !== m) : [...x.qualified_models, m].sort() }));
  const mine = (upcoming.data ?? [])
    .filter((a) => a.user_id === c.user_id && ['scheduled', 'active'].includes(a.flight.status) && (a.flight.arr_time ?? '') > new Date().toISOString())
    .sort((a, b) => (a.flight.dep_time ?? '').localeCompare(b.flight.dep_time ?? ''));
  const dep = (f: Flight) => (f.dep_time && f.origin ? localTime(f.dep_time, tz[f.origin] ?? 'Asia/Seoul') : '');

  async function save() {
    try {
      await ops.saveCrew.mutateAsync({ user_id: c.user_id, ...v, display_name: v.display_name.trim() });
      toast('저장했습니다.');
      onClose();
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  return (
    <Dialog open title={`${c.display_name} (${c.crew_id})`} onClose={onClose} width={540}
      footer={<><Button onClick={onClose}>취소</Button><Button variant="primary" disabled={!ok || ops.saveCrew.isPending} onClick={save}>저장</Button></>}>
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
      <div className="flex flex-col gap-3">
        <Field label="이름 (요청 담당자로 표시)"><input className={inputClass} value={v.display_name} maxLength={30} onChange={(e) => setV({ ...v, display_name: e.target.value })} /></Field>
        <div className="grid grid-cols-2 gap-3">
          <Field label="직급">
            <select className={inputClass} value={v.rank} onChange={(e) => setV({ ...v, rank: e.target.value as CrewRank })}>
              <option value="purser">사무장</option>
              <option value="crew">승무원</option>
            </select>
          </Field>
          <Field label="상태">
            <select className={inputClass} value={v.status} onChange={(e) => setV({ ...v, status: e.target.value as CrewStatus })}>
              {(Object.keys(STATUS_LABEL) as CrewStatus[]).map((s) => <option key={s} value={s}>{STATUS_LABEL[s]}</option>)}
            </select>
          </Field>
        </div>
        <Field label="자격 기종 (아무것도 고르지 않으면 모든 기종)">
          <div className="flex flex-wrap gap-2">
            {models.map((m) => {
              const on = v.qualified_models.includes(m);
              return <button key={m} type="button" onClick={() => toggle(m)}
                className={`rounded-full border px-3 py-1 text-sm font-bold ${on ? 'border-blue bg-[#EAF3FA] text-navy' : 'border-line text-muted'}`}>{on ? '✓ ' : ''}{m}</button>;
            })}
            {models.length === 0 && <span className="text-sm text-muted">기체 화면에서 기종을 먼저 입력하세요.</span>}
          </div>
        </Field>
        {v.status !== 'active' && <p className="text-xs text-muted">휴가·병가로 바꿔도 이미 한 편성은 남고, 경고에 뜹니다.</p>}
        <div>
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
        <p className="text-xs text-muted">계정은 프로젝트 폴더에서 <code className="rounded bg-panel px-1">dart run tool/create_crew_accounts.dart</code>로 만듭니다.</p>
      </div>
    </Dialog>
  );
}
