import { Fragment, useMemo, useState } from 'react';
import { useNavigate } from 'react-router';
import { createColumnHelper, flexRender, getCoreRowModel, getSortedRowModel, useReactTable, type SortingState } from '@tanstack/react-table';
import { useAircraft, useAirports, useFlightStats, useFlights, useOps, usePending, useRoutes } from '../lib/api';
import { alternativeFlightNos, cleanFlightNo, FLIGHT_NO_HINT, validFlightNo } from '../lib/flightNo';
import { useCrewByFlight } from '../lib/useCrewByFlight';
import { direction, pairFlights, type Turn } from '../lib/pairing';
import { errorText } from '../lib/errors';
import { TOTAL_SEATS, airportLabel, AIRPORTS } from '../lib/shared';
import { addDays, dateLabel, daysBetween, delayMinutes, durationLabel, localDate, localTime, todayKst } from '../lib/time';
import type { Flight, FlightStatus } from '../lib/types';
import { Badge, Button, Card, Dialog, Empty, Field, inputClass, MenuButton, MenuItem, NumberInput, TimeInput, useConfirm, useToast } from '../components/ui';
import { FlightCrewDialog } from '../components/FlightCrewDialog';

// UI_SPEC 6.3 운항편 — 줄을 누르면 운항편 상세(6.10)

const STATUS: Record<FlightStatus, { label: string; tone: 'blue' | 'green' | 'gray' | 'red' }> = {
  scheduled: { label: '예정', tone: 'blue' },
  active: { label: '운항 중', tone: 'green' },
  closed: { label: '종료', tone: 'gray' },
  cancelled: { label: '결항', tone: 'red' },
};

export function StatusBadge({ f }: { f: Flight }) {
  const s = STATUS[f.status] ?? STATUS.closed;
  const late = f.status === 'scheduled' ? delayMinutes(f.dep_time, f.sched_dep_time) : 0;
  return (
    <span className="inline-flex items-center gap-1.5">
      <Badge tone={s.tone}>{s.label}</Badge>
      {late > 0 && <Badge tone="orange">지연 +{late}분</Badge>}
    </span>
  );
}

const col = createColumnHelper<Flight>();

export function FlightsPage() {
  const today = todayKst();
  const [from, setFrom] = useState(today);
  const [to, setTo] = useState(addDays(today, 6));
  const [search, setSearch] = useState('');
  const [status, setStatus] = useState<'all' | FlightStatus>('all');
  const [showTest, setShowTest] = useState(false);
  const [sorting, setSorting] = useState<SortingState>([]);
  const [editing, setEditing] = useState<Flight | null>(null);
  const [crewFor, setCrewFor] = useState<Flight | null>(null);
  const navigate = useNavigate();
  const [dialog, setDialog] = useState<'generate' | 'temp' | null>(null);
  const [showPending, setShowPending] = useState(false);
  const [view, setView] = useState<'time' | 'pair'>('time');
  const pending = usePending();
  const nPending = (pending.data ?? []).reduce((n, p) => n + p.pending, 0);
  const crewBy = useCrewByFlight(from, to);

  const flights = useFlights(from, to);
  const stats = useFlightStats(from, to);
  const tz = useAirports().data ?? {};
  const ops = useOps();
  const toast = useToast();
  const { confirm, confirmNode } = useConfirm();

  const rows = useMemo(() => {
    const q = search.trim().toUpperCase();
    return (flights.data ?? []).filter(
      (f) => (showTest || !f.flight_no.startsWith('ZZ')) && (status === 'all' || f.status === status) && (!q || f.flight_no.includes(q) || f.tail_no.includes(q)),
    );
  }, [flights.data, search, status, showTest]);

  async function act(f: Flight, kind: 'cancel' | 'restore' | 'delete' | 'start' | 'end') {
    const booked = stats.data?.[f.id] ?? 0;
    const name = `${f.flight_no} ${dateLabel(f.flight_date)}`;
    if (kind === 'start' && !(await confirm('비행 시작', `${name} 비행을 시작할까요?\n승객이 기내 서비스를 요청할 수 있게 됩니다.`, '비행 시작'))) return;
    if (kind === 'end' && !(await confirm('비행 종료', `${name} 비행을 종료할까요?\n승객이 더 이상 요청을 보낼 수 없습니다.`, '비행 종료', true))) return;
    if (kind === 'cancel' && !(await confirm('결항 처리', `${name} 운항편을 결항 처리할까요?\n예약 ${booked}건은 그대로 남습니다.`, '결항 처리', true))) return;
    if (kind === 'delete' && !(await confirm('운항편 삭제', `${name} 운항편을 삭제할까요? 되돌릴 수 없습니다.\n취소된 예약 기록이 있으면 함께 지워집니다.`, '삭제', true))) return;
    try {
      if (kind === 'cancel') await ops.cancelFlight.mutateAsync(f.id);
      if (kind === 'restore') await ops.restoreFlight.mutateAsync(f.id);
      if (kind === 'delete') await ops.deleteFlight.mutateAsync(f.id);
      if (kind === 'start') await ops.startFlight.mutateAsync(f);
      if (kind === 'end') await ops.endFlight.mutateAsync(f.id);
      toast({ cancel: '결항 처리했습니다.', restore: '결항을 취소했습니다.', delete: '삭제했습니다.', start: '비행을 시작했습니다.', end: '비행을 종료했습니다.' }[kind]);
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  const columns = useMemo(
    () => [
      col.accessor('flight_date', { header: '날짜', cell: (c) => dateLabel(c.getValue()) }),
      col.accessor('flight_no', { header: '편명', cell: (c) => <span className="font-extrabold text-navy">{c.getValue()}</span> }),
      col.display({
        id: 'route', header: '구간',
        cell: ({ row: { original: f } }) => {
          if (!f.origin) return <span className="text-muted">스케줄 없음</span>;
          const d = direction(f);
          return (
            <span className="inline-flex items-center gap-1.5">
              {d && (
                <span title={d === 'out' ? `가는 편 (${f.origin} 출발)` : `오는 편 (${f.destination} 도착)`} aria-label={d === 'out' ? '가는 편' : '오는 편'}
                  className={`inline-flex h-5 w-5 items-center justify-center rounded-md text-xs font-extrabold ${d === 'out' ? 'bg-[#EAF3FA] text-blue' : 'bg-[#F6EEDC] text-[#8A6116]'}`}>{d === 'out' ? '↗' : '↙'}</span>
              )}
              {airportLabel(f.origin)} → {airportLabel(f.destination)}
            </span>
          );
        },
      }),
      col.accessor('dep_time', {
        header: '출발',
        cell: ({ row: { original: f } }) => {
          if (!f.dep_time || !f.origin) return '-';
          const z = tz[f.origin] ?? 'Asia/Seoul';
          const late = delayMinutes(f.dep_time, f.sched_dep_time);
          return late > 0 && f.sched_dep_time ? (
            <span className="num"><s className="mr-1 text-muted">{localTime(f.sched_dep_time, z)}</s><b className="text-warn">{localTime(f.dep_time, z)}</b></span>
          ) : <span className="num">{localTime(f.dep_time, z)}</span>;
        },
      }),
      col.display({
        id: 'arr', header: '도착',
        cell: ({ row: { original: f } }) => (f.arr_time && f.destination ? <span className="num">{localTime(f.arr_time, tz[f.destination] ?? 'Asia/Seoul')}</span> : '-'),
      }),
      col.accessor('tail_no', { header: '기체', cell: (c) => <span className="num">{c.getValue()}</span> }),
      col.display({
        id: 'booking',
        header: () => <span title="예약 좌석 / 전체 좌석 · 예약률(Booking Load Factor)">예약</span>,
        cell: ({ row: { original: f } }) => {
          const n = stats.data?.[f.id] ?? 0;
          const pct = Math.min(100, (n / TOTAL_SEATS) * 100);
          if (f.status === 'cancelled' && n > 0) return <Badge tone="orange">처리 대기 {n}건</Badge>;
          return (
            <div className="w-32">
              <div className="num text-xs font-bold">{n} / {TOTAL_SEATS} <span className="font-medium text-muted">· {Math.round(pct)}%</span></div>
              <div className="mt-1 h-1.5 rounded-full bg-line"><div className="h-1.5 rounded-full bg-gold" style={{ width: `${pct}%` }} /></div>
            </div>
          );
        },
      }),
      col.display({
        id: 'crew', header: '승무원',
        cell: ({ row: { original: f } }) => {
          const c = crewBy[f.id];
          const done = f.status === 'closed' || f.status === 'cancelled';
          if (!c) return done ? <span className="text-muted">-</span> : <Badge tone="orange">미편성</Badge>;
          return (
            <span className={`inline-flex items-center gap-1.5 ${done ? 'text-muted' : ''}`}>
              <span className="num">{c.count}명</span>
              {c.purser ? <span className="font-bold">★ {c.purser}</span> : !done && <Badge tone="orange">사무장 없음</Badge>}
            </span>
          );
        },
      }),
      col.accessor('status', { header: '상태', cell: ({ row: { original: f } }) => <StatusBadge f={f} /> }),
      col.display({
        id: 'menu', header: '',
        cell: ({ row: { original: f } }) => {
          const booked = stats.data?.[f.id] ?? 0;
          return (
            <MenuButton>
              {(close) => (
                <>
                  <MenuItem close={close} onClick={() => navigate(`/flights/${f.id}`)}>상세 보기</MenuItem>
                  {f.status === 'scheduled' && <MenuItem close={close} onClick={() => act(f, 'start')}>비행 시작</MenuItem>}
                  {f.status === 'active' && <MenuItem close={close} danger onClick={() => act(f, 'end')}>비행 종료</MenuItem>}
                  {f.status !== 'cancelled' && <MenuItem close={close} onClick={() => setCrewFor(f)}>승무원 편성</MenuItem>}
                  {f.status === 'scheduled' && <MenuItem close={close} onClick={() => setEditing(f)}>수정</MenuItem>}
                  {f.status === 'scheduled' && <MenuItem close={close} danger onClick={() => act(f, 'cancel')}>결항 처리</MenuItem>}
                  {f.status === 'cancelled' && <MenuItem close={close} onClick={() => act(f, 'restore')}>결항 취소</MenuItem>}
                  {(f.status === 'scheduled' || f.status === 'cancelled') && booked === 0 && <MenuItem close={close} danger onClick={() => act(f, 'delete')}>삭제</MenuItem>}
                  {f.status === 'closed' && <span className="px-3 py-2 text-xs text-muted">종료된 편은 바꿀 수 없습니다</span>}
                </>
              )}
            </MenuButton>
          );
        },
      }),
    ],
    [tz, stats.data, crewBy],
  );

  const paired = useMemo(() => (view === 'pair' ? pairFlights(rows) : null), [rows, view]);
  const roleOf = useMemo(() => new Map((paired ?? []).map((p) => [p.flight.id, p])), [paired]);
  // 표에 넘기는 data·state는 렌더마다 새로 만들면 안 됨: 새 배열 → 정렬 다시 → 표 상태 초기화 → 다시 그림이 끝없이 돎 (v4.6 왕복 묶기 멈춤)
  const tableData = useMemo(() => (paired ? paired.map((p) => p.flight) : rows), [paired, rows]);
  const tableSorting = useMemo(() => (paired ? NO_SORT : sorting), [paired, sorting]);
  const table = useReactTable({
    data: tableData, columns,
    state: { sorting: tableSorting }, onSortingChange: setSorting, enableSorting: !paired,
    getCoreRowModel: getCoreRowModel(), getSortedRowModel: getSortedRowModel(),
  });

  return (
    <div className="flex flex-col gap-4">
      <div className="flex flex-wrap items-end gap-3">
        <Field label="시작"><input type="date" className={inputClass} value={from} onChange={(e) => e.target.value && setFrom(e.target.value)} /></Field>
        <Field label="끝"><input type="date" className={inputClass} value={to} min={from} onChange={(e) => e.target.value && setTo(e.target.value)} /></Field>
        <Field label="편명·기체 검색"><input className={`${inputClass} w-36`} value={search} onChange={(e) => setSearch(e.target.value)} placeholder="KE901" /></Field>
        <Field label="상태">
          <select className={inputClass} value={status} onChange={(e) => setStatus(e.target.value as typeof status)}>
            <option value="all">전체</option>
            {(Object.keys(STATUS) as FlightStatus[]).map((s) => <option key={s} value={s}>{STATUS[s].label}</option>)}
          </select>
        </Field>
        <div className="inline-flex overflow-hidden rounded-[10px] border border-line bg-white" role="group" aria-label="보기">
          {([['time', '시간순'], ['pair', '왕복 묶기']] as const).map(([k, l]) => (
            <button key={k} type="button" aria-pressed={view === k} onClick={() => setView(k)}
              className={`h-9 px-3.5 text-sm font-bold ${view === k ? 'bg-navy text-white' : 'text-navy hover:bg-panel'}`}>{l}</button>
          ))}
        </div>
        <label className="flex h-9 items-center gap-2 text-sm font-bold text-muted">
          <input type="checkbox" checked={showTest} onChange={(e) => setShowTest(e.target.checked)} /> 점검용 편 보기
        </label>
        {nPending > 0 && (
          <button type="button" className="flex h-9 items-center" onClick={() => setShowPending((v) => !v)}>
            <Badge tone="orange">결항편 처리 대기 {nPending}건 {showPending ? '▴' : '▾'}</Badge>
          </button>
        )}
        <div className="ml-auto flex gap-2">
          <Button onClick={() => setDialog('temp')}>＋ 임시편 만들기</Button>
          <Button variant="primary" onClick={() => setDialog('generate')}>정기 스케줄로 만들기</Button>
        </div>
      </div>

      {showPending && nPending > 0 && (
        <Card className="px-4 py-3">
          <ul className="flex flex-col gap-1 text-sm">
            {pending.data!.map((p) => (
              <li key={p.flight_uid}>
                <button type="button" className="font-bold text-[#A35F00] hover:underline" onClick={() => navigate(`/flights/${p.flight_uid}`)}>
                  {p.flight_no} {dateLabel(p.flight_date)} · 대기 {p.pending}건
                </button>
              </li>
            ))}
          </ul>
          <p className="mt-2 text-xs text-muted">승객이 고객 앱에서 다른 편으로 변경하거나 취소하면 줄어듭니다.</p>
        </Card>
      )}

      <Card className="overflow-x-auto">
        <table className="w-full min-w-[1040px] text-sm [&_td]:whitespace-nowrap [&_th]:whitespace-nowrap">
          <thead>
            {table.getHeaderGroups().map((hg) => (
              <tr key={hg.id} className="bg-panel text-left">
                {hg.headers.map((h) => (
                  <th
                    key={h.id}
                    onClick={h.column.getToggleSortingHandler()}
                    className={`px-4 py-2.5 text-xs font-extrabold text-muted ${h.column.getCanSort() ? 'cursor-pointer select-none' : ''}`}
                  >
                    {flexRender(h.column.columnDef.header, h.getContext())}
                    {{ asc: ' ▲', desc: ' ▼' }[h.column.getIsSorted() as string] ?? ''}
                  </th>
                ))}
              </tr>
            ))}
          </thead>
          <tbody>
            {table.getRowModel().rows.map((r) => {
              const p = roleOf.get(r.original.id);
              const linked = p?.role != null;
              return (
                <Fragment key={r.id}>
                  <tr onClick={() => navigate(`/flights/${r.original.id}`)}
                    className={`h-11 cursor-pointer hover:bg-panel ${p?.role === 'second' ? '' : 'border-t border-line'} ${r.original.status === 'cancelled' ? 'text-muted' : ''}`}>
                    {r.getVisibleCells().map((c, i) => (
                      <td key={c.id} className={`px-4 py-1.5 ${i === 0 && linked ? 'border-l-[3px] border-l-blue/70' : i === 0 && paired ? 'border-l-[3px] border-l-transparent' : ''}`}>
                        {flexRender(c.column.columnDef.cell, c.getContext())}
                      </td>
                    ))}
                  </tr>
                  {p?.role === 'first' && p.turn && <TurnRow turn={p.turn} span={r.getVisibleCells().length} />}
                </Fragment>
              );
            })}
          </tbody>
        </table>
        {flights.isLoading && <Empty>불러오는 중…</Empty>}
        {flights.error && <Empty>운항편을 불러오지 못했습니다.</Empty>}
        {!flights.isLoading && !flights.error && rows.length === 0 && <Empty>이 기간에 운항편이 없습니다. [정기 스케줄로 만들기]로 만들 수 있습니다.</Empty>}
      </Card>

      <GenerateDialog open={dialog === 'generate'} onClose={() => setDialog(null)} />
      <TempFlightDialog open={dialog === 'temp'} onClose={() => setDialog(null)} />
      <EditFlightDialog flight={editing} onClose={() => setEditing(null)} />
      {crewFor && <FlightCrewDialog flight={crewFor} onClose={() => setCrewFor(null)} />}
      {confirmNode}
    </div>
  );
}

const NO_SORT: SortingState = [];

// 왕복 묶기: 가는 편과 복편 사이 회항 정보 (UI_SPEC 6.3)
function TurnRow({ turn, span }: { turn: Turn; span: number }) {
  const short = turn.minutes < 45;
  return (
    <tr className="h-6 bg-panel/60 text-xs">
      <td colSpan={span} className="border-l-[3px] border-l-blue/70 px-4">
        <span className={`font-bold ${short ? 'text-[#A35F00]' : 'text-muted'}`}>↻ 회항 {durationLabel(turn.minutes)}{short ? ' (45분 미만)' : ''}</span>
        <span className="text-muted"> · </span>
        {turn.sameTail
          ? <span className="num text-muted">{turn.fromTail} 같은 기체</span>
          : <span className="num font-bold text-[#A35F00]">기체 다름 {turn.fromTail} → {turn.toTail}</span>}
      </td>
    </tr>
  );
}

// [정기 스케줄로 만들기] — 기간 · 편명 → 미리보기 → 만들기 (같은 편명의 기간(시즌)은 서버가 날짜별로 고름)
function GenerateDialog({ open, onClose }: { open: boolean; onClose: () => void }) {
  const today = todayKst();
  const [from, setFrom] = useState(today);
  const [to, setTo] = useState(addDays(today, 13));
  const [picked, setPicked] = useState<string[]>([]); // 처음엔 아무것도 고르지 않음 (v4.7)
  const activeRoutes = (useRoutes().data ?? []).filter((r) => r.active);
  const routes = activeRoutes.filter((r, i) => activeRoutes.findIndex((x) => x.flight_no === r.flight_no) === i); // 편명별 하나 (기간은 아래 계산에서)
  const existing = useFlights(from, to);
  const ops = useOps();
  const toast = useToast();
  const span = daysBetween(from, to);
  const badRange = span < 0 || span > 30;

  const count = useMemo(() => {
    if (badRange) return 0;
    const have = new Set((existing.data ?? []).map((f) => f.id));
    let n = 0;
    for (const r of activeRoutes) {
      if (!picked.includes(r.flight_no)) continue;
      for (let d = from; d <= to; d = addDays(d, 1)) {
        if (d < r.valid_from || d > r.valid_to) continue;
        const dow = ((new Date(`${d}T00:00:00Z`).getUTCDay() + 6) % 7) + 1;
        if (!r.days.includes(dow)) continue;
        if (!have.has(`${r.flight_no}-${d.replaceAll('-', '')}`)) n++;
      }
    }
    return n;
  }, [activeRoutes, picked, from, to, existing.data, badRange]);

  async function make() {
    try {
      const n = await ops.generate.mutateAsync({ from, to, flightNos: allPicked ? null : picked });
      toast(n > 0 ? `운항편 ${n}편을 만들었습니다.` : '새로 만들 운항편이 없습니다.');
      onClose();
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  const allPicked = routes.length > 0 && routes.every((r) => picked.includes(r.flight_no));
  const toggle = (no: string) => setPicked((cur) => (cur.includes(no) ? cur.filter((x) => x !== no) : [...cur, no]));
  const toggleAll = () => setPicked(allPicked ? [] : routes.map((r) => r.flight_no));

  return (
    <Dialog open={open} title="정기 스케줄로 운항편 만들기" onClose={onClose}
      footer={<><Button onClick={onClose}>취소</Button><Button variant="primary" disabled={badRange || picked.length === 0 || count === 0 || ops.generate.isPending} onClick={make}>만들기</Button></>}>
      <div className="flex flex-col gap-4">
        <div className="grid grid-cols-2 gap-3">
          <Field label="시작"><input type="date" className={inputClass} value={from} onChange={(e) => e.target.value && setFrom(e.target.value)} /></Field>
          <Field label="끝 (최대 31일)"><input type="date" className={inputClass} value={to} min={from} onChange={(e) => e.target.value && setTo(e.target.value)} /></Field>
        </div>
        <Field label={`편명 (${picked.length} / ${routes.length} 선택)`}>
          <div className="flex flex-wrap gap-2">
            <button type="button" aria-pressed={allPicked} onClick={toggleAll} className={`rounded-full border px-3 py-1 text-sm font-bold ${allPicked ? 'border-blue bg-[#EAF3FA] text-navy' : 'border-line text-muted'}`}>{allPicked ? '✓ 전체 (모두 풀기)' : '전체 선택'}</button>
            {routes.map((r) => {
              const on = picked.includes(r.flight_no);
              return (
                <button key={r.flight_no} type="button" onClick={() => toggle(r.flight_no)}
                  className={`rounded-full border px-3 py-1 text-sm font-bold ${on ? 'border-blue bg-[#EAF3FA] text-navy' : 'border-line text-muted'}`}>
                  {on ? '✓ ' : ''}{r.flight_no}
                </button>
              );
            })}
          </div>
        </Field>
        <p className={`rounded-xl px-4 py-3 text-sm font-bold ${badRange ? 'bg-[#FDECEC] text-danger' : 'bg-panel text-navy'}`}>
          {badRange ? '기간을 다시 확인해 주세요(최대 31일).' : picked.length === 0 ? '만들 편명을 골라 주세요.' : `새로 만들 운항편 ${count}편 (이미 있는 날짜는 건너뜀)`}
        </p>
      </div>
    </Dialog>
  );
}

// [＋ 임시편 만들기]
function TempFlightDialog({ open, onClose }: { open: boolean; onClose: () => void }) {
  const [v, setV] = useState({ flightNo: '', date: todayKst(), origin: 'ICN', destination: 'NRT', depLocal: '09:00', h: 2, m: 0, tail: '', price: 0 });
  const aircraft = (useAircraft().data ?? []).filter((a) => a.in_service);
  const ops = useOps();
  const toast = useToast();
  const set = (p: Partial<typeof v>) => setV((x) => ({ ...x, ...p }));
  const sameDay = useFlights(v.date, v.date);
  const formatOk = validFlightNo(v.flightNo);
  const exists = formatOk && (sameDay.data ?? []).some((f) => f.flight_no === v.flightNo);

  async function save() {
    try {
      await ops.createFlight.mutateAsync({
        flightNo: v.flightNo, date: v.date, origin: v.origin, destination: v.destination, depLocal: v.depLocal,
        durationMin: v.h * 60 + v.m, tail: v.tail || aircraft[0]?.tail_no || '', price: v.price,
      });
      toast(`${v.flightNo.toUpperCase()} 임시편을 만들었습니다.`);
      onClose();
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  return (
    <Dialog open={open} title="임시편 만들기" onClose={onClose}
      footer={<><Button onClick={onClose}>취소</Button><Button variant="primary" disabled={!formatOk || exists || ops.createFlight.isPending} onClick={save}>만들기</Button></>}>
      <div className="grid grid-cols-2 gap-3">
        <Field label="편명"><input className={inputClass} value={v.flightNo} maxLength={8} onChange={(e) => set({ flightNo: cleanFlightNo(e.target.value) })} placeholder="KE9901" /></Field>
        <Field label="날짜 (출발 공항 기준)"><input type="date" className={inputClass} value={v.date} onChange={(e) => set({ date: e.target.value })} /></Field>
        <AirportSelect label="출발 공항" value={v.origin} onChange={(origin) => set({ origin })} />
        <AirportSelect label="도착 공항" value={v.destination} onChange={(destination) => set({ destination })} />
        <Field label="출발 시각 (현지, 0930처럼 숫자로)"><TimeInput value={v.depLocal} onChange={(depLocal) => set({ depLocal })} /></Field>
        <DurationInput h={v.h} m={v.m} onChange={(h, m) => set({ h, m })} />
        <Field label="기체">
          <select className={inputClass} value={v.tail || aircraft[0]?.tail_no || ''} onChange={(e) => set({ tail: e.target.value })}>
            {aircraft.map((a) => <option key={a.tail_no} value={a.tail_no}>{a.tail_no}{a.model ? ` · ${a.model}` : ''}</option>)}
          </select>
        </Field>
        <Field label="가격 (원)"><NumberInput comma value={v.price} onChange={(price) => set({ price })} aria-label="가격" /></Field>
        <div className="col-span-2 text-xs">
          {v.flightNo && !formatOk ? <p className="font-bold text-danger">편명 형식이 맞지 않습니다. {FLIGHT_NO_HINT}</p> : <p className="text-muted">{FLIGHT_NO_HINT}</p>}
          {exists && (
            <div className="mt-2 rounded-xl bg-[#FDECEC] px-3 py-2.5 text-danger">
              <p className="font-bold">{v.flightNo} {dateLabel(v.date)} 운항편이 이미 있습니다. 같은 날 같은 편명은 1편만 운항합니다.</p>
              <div className="mt-2 flex flex-wrap gap-2">
                {alternativeFlightNos(v.flightNo).map((a) => (
                  <button key={a.no} type="button" onClick={() => set({ flightNo: a.no })}
                    className="rounded-full border border-[#F3C7C7] bg-white px-3 py-1 font-bold text-navy hover:bg-panel">{a.no} <span className="font-medium text-muted">{a.label}</span></button>
                ))}
              </div>
            </div>
          )}
        </div>
      </div>
    </Dialog>
  );
}

// 수정 (예정만): 기체 · 출발 · 소요 · 가격
export function EditFlightDialog({ flight, onClose }: { flight: Flight | null; onClose: () => void }) {
  return flight ? <EditFlightForm key={flight.id} flight={flight} onClose={onClose} /> : null;
}

function EditFlightForm({ flight: f, onClose }: { flight: Flight; onClose: () => void }) {
  const tz = useAirports().data ?? {};
  const z = (f.origin && tz[f.origin]) || 'Asia/Seoul';
  const dur = f.dep_time && f.arr_time ? Math.round((Date.parse(f.arr_time) - Date.parse(f.dep_time)) / 60000) : 120;
  const [v, setV] = useState({
    tail: f.tail_no,
    depLocal: f.dep_time ? localTime(f.dep_time, z) : '09:00',
    nextDay: f.dep_time ? localDate(f.dep_time, z) > f.flight_date : false,
    h: Math.floor(dur / 60), m: dur % 60,
    price: f.price ?? 0,
  });
  const aircraft = useAircraft().data ?? [];
  const ops = useOps();
  const toast = useToast();
  const set = (p: Partial<typeof v>) => setV((x) => ({ ...x, ...p }));
  // 처음 정한 출발(지연 기준): 원래 출발이 있으면 그것, 없으면 지금 출발
  const orig = f.sched_dep_time ?? f.dep_time;
  const origMin = orig ? clockMin(localTime(orig, z)) + (localDate(orig, z) > f.flight_date ? 1440 : 0) : null;
  const newMin = clockMin(v.depLocal) + (v.nextDay ? 1440 : 0);
  const late = origMin == null ? 0 : newMin - origMin;
  const delayTo = (n: number) => {
    if (origMin == null) return;
    const x = origMin + n;
    set({ depLocal: minClock(x), nextDay: x >= 1440 });
  };

  async function save() {
    try {
      await ops.updateFlight.mutateAsync({ id: f.id, tail: v.tail, depLocal: v.depLocal, dayOffset: v.nextDay ? 1 : 0, durationMin: v.h * 60 + v.m, price: v.price });
      toast('저장했습니다.');
      onClose();
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  return (
    <Dialog open title={`${f.flight_no} ${dateLabel(f.flight_date)} 수정`} onClose={onClose}
      footer={<><Button onClick={onClose}>취소</Button><Button variant="primary" disabled={ops.updateFlight.isPending} onClick={save}>저장</Button></>}>
      <div className="grid grid-cols-2 gap-3">
        <Field label="기체">
          <select className={inputClass} value={v.tail} onChange={(e) => set({ tail: e.target.value })}>
            {aircraft.map((a) => <option key={a.tail_no} value={a.tail_no} disabled={!a.in_service}>{a.tail_no}{a.model ? ` · ${a.model}` : ''}{a.in_service ? '' : ' (정비 중)'}</option>)}
          </select>
        </Field>
        <Field label="가격 (원)"><NumberInput comma value={v.price} onChange={(price) => set({ price })} aria-label="가격" /></Field>
        <Field label={`출발 시각 (${airportLabel(f.origin)} 현지, 0930처럼 숫자로)`}>
          <TimeInput value={v.depLocal} onChange={(depLocal) => set({ depLocal })} aria-label="출발 시각" />
        </Field>
        <DurationInput h={v.h} m={v.m} onChange={(h, m) => set({ h, m })} />
        {origMin != null && (
          <div className="col-span-2 flex flex-col gap-2 rounded-xl bg-panel px-4 py-3">
            <div className="flex flex-wrap items-center gap-1.5">
              <span className="mr-1 text-xs font-extrabold text-muted">지연</span>
              {[10, 30, 60, 90, 120].map((n) => (
                <button key={n} type="button" onClick={() => delayTo(n)} aria-pressed={late === n}
                  className={`rounded-full border px-3 py-1 text-sm font-bold ${late === n ? 'border-[#E5B567] bg-[#FFF1DC] text-[#A35F00]' : 'border-line bg-white text-navy hover:bg-[#FFF8EC]'}`}>
                  +{durationLabel(n)}
                </button>
              ))}
              <button type="button" onClick={() => delayTo(0)} disabled={late === 0}
                className="rounded-full border border-line bg-white px-3 py-1 text-sm font-bold text-muted hover:bg-panel disabled:opacity-40">정시로</button>
            </div>
            <p className="num text-sm">
              <span className="text-muted">처음 정한 출발 </span><b>{minClock(origMin)}{origMin >= 1440 ? ' (+1)' : ''}</b>
              {late > 0 && <> <span className="text-muted">→</span> <b className="text-[#A35F00]">지연 {durationLabel(late)}</b> <span className="text-muted">→</span> <b className="text-[#A35F00]">{v.depLocal}{v.nextDay ? ' (+1)' : ''} 출발</b></>}
              {late < 0 && <> <span className="text-muted">→</span> <b className="text-blue">{durationLabel(-late)} 앞당김 → {v.depLocal} 출발</b></>}
              {late === 0 && <span className="text-muted"> · 정시</span>}
            </p>
          </div>
        )}
        <label className="col-span-2 flex items-center gap-2 text-sm font-bold text-muted">
          <input type="checkbox" checked={v.nextDay} onChange={(e) => set({ nextDay: e.target.checked })} /> 출발이 다음 날로 넘어감 (자정 넘어 지연)
        </label>
        <p className="col-span-2 text-xs text-muted">편명과 운항 날짜({f.flight_no} {dateLabel(f.flight_date).split(' ')[0]})는 바뀌지 않습니다. 가격을 바꿔도 이미 산 티켓의 금액은 그대로입니다.</p>
      </div>
    </Dialog>
  );
}

/** '09:30' → 570 */
function clockMin(hhmm: string) {
  const [h, m] = hhmm.split(':').map(Number);
  return h * 60 + m;
}
/** 1470 → '00:30' (날 넘김은 따로 표시) */
function minClock(min: number) {
  const x = ((min % 1440) + 1440) % 1440;
  return `${String(Math.floor(x / 60)).padStart(2, '0')}:${String(x % 60).padStart(2, '0')}`;
}

export function AirportSelect({ label, value, onChange }: { label: string; value: string; onChange: (v: string) => void }) {
  return (
    <Field label={label}>
      <select className={inputClass} value={value} onChange={(e) => onChange(e.target.value)}>
        {AIRPORTS.map((a) => <option key={a.code} value={a.code}>{a.code} {a.ko}</option>)}
      </select>
    </Field>
  );
}

export function DurationInput({ h, m, onChange }: { h: number; m: number; onChange: (h: number, m: number) => void }) {
  return (
    <Field label="소요 시간">
      <div className="flex items-center gap-1.5 text-sm">
        <NumberInput className="w-16" max={20} value={h} onChange={(x) => onChange(x, m)} aria-label="시간" />시간
        <NumberInput className="w-16" max={59} value={m} onChange={(x) => onChange(h, x)} aria-label="분" />분
      </div>
    </Field>
  );
}

