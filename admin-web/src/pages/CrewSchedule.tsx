import { useMemo, useState } from 'react';
import { useAirports, useAssignments, useCrew, useFlights, useWarnings } from '../lib/api';
import { STATUS_LABEL, warningText } from '../lib/crew';
import { addDays, dateLabel, localTime, mondayOf, todayKst } from '../lib/time';
import type { Assignment, Flight } from '../lib/types';
import { zoneLabel } from '../lib/zones';
import { Badge, Button, Card, Empty } from '../components/ui';
import { FlightCrewDialog } from '../components/FlightCrewDialog';

// UI_SPEC 6.9 승무원 배치 (승무원 × 날짜 주간 표)

const CHIP: Record<string, string> = {
  scheduled: 'border-[#BFD7EE] bg-[#E3EFFA] text-[#215A8C]',
  active: 'border-[#BFE3CC] bg-[#E4F4EA] text-[#21653F]',
  closed: 'border-line bg-[#EEF1F4] text-muted',
  cancelled: 'border-[#F3C7C7] bg-[#FDECEC] text-danger line-through',
};

export function CrewSchedulePage() {
  const [start, setStart] = useState(() => mondayOf(todayKst()));
  const end = addDays(start, 6);
  const days = Array.from({ length: 7 }, (_, i) => addDays(start, i));
  const crew = useCrew();
  const assignments = useAssignments(start, end);
  const flights = useFlights(start, end);
  const warnings = useWarnings(start, end);
  const tz = useAirports().data ?? {};
  const [open, setOpen] = useState<Flight | null>(null);
  const [showTest, setShowTest] = useState(false);
  const [showWarn, setShowWarn] = useState(false);

  const warnFlights = useMemo(() => new Set((warnings.data ?? []).map((w) => w.flight_uid).filter(Boolean)), [warnings.data]);
  const byCell = useMemo(() => {
    const m: Record<string, Assignment[]> = {};
    for (const a of assignments.data ?? []) (m[`${a.user_id}|${a.flight.flight_date}`] ??= []).push(a);
    for (const k in m) m[k].sort((a, b) => (a.flight.dep_time ?? '').localeCompare(b.flight.dep_time ?? ''));
    return m;
  }, [assignments.data]);
  const byFlight = useMemo(() => {
    const m: Record<string, Assignment[]> = {};
    for (const a of assignments.data ?? []) (m[a.flight_uid] ??= []).push(a);
    return m;
  }, [assignments.data]);
  const crewName = (uid: string) => crew.data?.find((c) => c.user_id === uid)?.display_name ?? '';
  const weekFlights = (flights.data ?? []).filter((f) => (showTest || !f.flight_no.startsWith('ZZ')) && f.status !== 'cancelled');
  const dep = (f: Flight) => (f.dep_time && f.origin ? localTime(f.dep_time, tz[f.origin] ?? 'Asia/Seoul') : '');
  const nWarn = warnings.data?.length ?? 0;
  const md = (ymd: string) => dateLabel(ymd);

  return (
    <div className="flex flex-col gap-4">
      <div className="flex flex-wrap items-center gap-2">
        <Button onClick={() => setStart(addDays(start, -7))}>◀ 이전 주</Button>
        <span className="px-2 text-sm font-extrabold text-navy">{md(start)} ~ {md(end)}</span>
        <Button onClick={() => setStart(addDays(start, 7))}>다음 주 ▶</Button>
        <Button onClick={() => setStart(mondayOf(todayKst()))}>이번 주</Button>
        <label className="ml-3 flex items-center gap-2 text-sm font-bold text-muted">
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
          <p className="mt-2 text-xs text-muted">경고는 막지 않고 알려 주기만 합니다(DESIGN_V4 11장).</p>
        </Card>
      )}

      <Card className="overflow-x-auto">
        <table className="w-full min-w-[980px] table-fixed text-sm">
          <thead>
            <tr className="bg-panel text-left text-xs font-extrabold text-muted">
              <th className="w-40 px-3 py-2.5">승무원</th>
              {days.map((d) => <th key={d} className={`px-2 py-2.5 ${d === todayKst() ? 'text-navy' : ''}`}>{md(d)}</th>)}
            </tr>
          </thead>
          <tbody>
            {(crew.data ?? []).map((c) => (
              <tr key={c.user_id} className={`border-t border-line align-top ${c.status !== 'active' ? 'opacity-50' : ''}`}>
                <td className="px-3 py-2">
                  <div className="font-extrabold text-navy">{c.display_name}</div>
                  <div className="text-xs text-muted">{c.crew_id}{c.rank === 'purser' ? ' · 사무장' : ''}{c.status !== 'active' ? ` · ${STATUS_LABEL[c.status]}` : ''}</div>
                </td>
                {days.map((d) => (
                  <td key={d} className="px-1.5 py-1.5">
                    <div className="flex flex-col gap-1">
                      {(byCell[`${c.user_id}|${d}`] ?? []).filter((a) => showTest || !a.flight.flight_no.startsWith('ZZ')).map((a) => (
                        <button key={a.id} type="button" onClick={() => setOpen(a.flight)}
                          className={`rounded-lg border px-2 py-1 text-left text-xs font-bold ${CHIP[a.flight.status]} ${warnFlights.has(a.flight_uid) ? 'outline-2 outline-warn' : ''}`}>
                          {a.is_purser ? '★ ' : ''}{a.flight.flight_no} {dep(a.flight)}
                          <div className="font-medium opacity-80">{zoneLabel(a.zone_from, a.zone_to)}</div>
                        </button>
                      ))}
                    </div>
                  </td>
                ))}
              </tr>
            ))}
          </tbody>
        </table>
        {crew.isLoading && <Empty>불러오는 중…</Empty>}
      </Card>

      <h2 className="mt-2 text-sm font-extrabold text-navy">이 주의 운항편</h2>
      <Card className="overflow-x-auto">
        <table className="w-full min-w-[760px] text-sm [&_td]:whitespace-nowrap">
          <tbody>
            {weekFlights.map((f) => {
              const list = byFlight[f.id] ?? [];
              const purser = list.find((a) => a.is_purser);
              return (
                <tr key={f.id} className="h-11 border-t border-line first:border-t-0 hover:bg-panel">
                  <td className="px-4">{md(f.flight_date)}</td>
                  <td className="px-4 font-extrabold text-navy">{f.flight_no}</td>
                  <td className="px-4">{f.origin ? `${f.origin}→${f.destination} ${dep(f)}` : <span className="text-muted">스케줄 없음</span>}</td>
                  <td className="num px-4">{f.tail_no}</td>
                  <td className="px-4">{list.length ? `배치 ${list.length}명` : <span className="text-muted">배치 없음</span>}</td>
                  <td className="px-4">{purser ? <Badge tone="gold">★ {crewName(purser.user_id)}</Badge> : list.length ? <Badge tone="orange">사무장 없음</Badge> : null}</td>
                  <td className="px-4 text-right"><Button variant={list.length ? 'secondary' : 'primary'} onClick={() => setOpen(f)}>배치</Button></td>
                </tr>
              );
            })}
          </tbody>
        </table>
        {!flights.isLoading && weekFlights.length === 0 && <Empty>이 주에 운항편이 없습니다.</Empty>}
      </Card>

      {open && <FlightCrewDialog flight={open} onClose={() => setOpen(null)} />}
    </div>
  );
}
