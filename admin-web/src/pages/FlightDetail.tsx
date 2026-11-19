import { useMemo, useState } from 'react';
import { Link, useNavigate, useParams } from 'react-router';
import { useAircraft, useAirports, useAssignments, useBookingSummary, useCrew, useFlights, useOps, usePassengerList, useTakenSeats } from '../lib/api';
import { errorText } from '../lib/errors';
import { TOTAL_SEATS, airportLabel } from '../lib/shared';
import { dateLabel, delayMinutes, durationLabel, flightDateOf, flightLabel, localTime, stampKst, won } from '../lib/time';
import { zoneLabel } from '../lib/zones';
import { Badge, Button, Card, Empty, inputClass, useConfirm, useToast } from '../components/ui';
import { SeatMap } from '../components/SeatMap';
import { FlightCrewDialog } from '../components/FlightCrewDialog';
import { EditFlightDialog, StatusBadge } from './Flights';

// UI_SPEC 6.10 운항편 상세 (v4.5에서 예매 현황을 대신함) — 명단은 바로 보임, 열람 기록 없음

export function FlightDetailPage() {
  const { id = '' } = useParams();
  const date = flightDateOf(id) ?? '';
  const navigate = useNavigate();
  const flights = useFlights(date, date);
  const f = flights.data?.find((x) => x.id === id) ?? null;
  const tz = useAirports().data ?? {};
  const model = useAircraft().data?.find((a) => a.tail_no === f?.tail_no)?.model;
  const summary = useBookingSummary(id).data;
  const taken = useTakenSeats(id);
  const list = usePassengerList(id);
  const crew = useCrew().data ?? [];
  const assignments = useAssignments(date, date);
  const ops = useOps();
  const toast = useToast();
  const { confirm, confirmNode } = useConfirm();
  const [crewOpen, setCrewOpen] = useState(false);
  const [editing, setEditing] = useState(false);
  const [q, setQ] = useState('');

  const names = useMemo(() => {
    const m: Record<string, string> = {};
    for (const p of list.data ?? []) if (p.status === 'confirmed') m[p.seat] = p.passenger_name;
    return m;
  }, [list.data]);
  const shown = useMemo(() => {
    const s = q.trim().toUpperCase();
    return (list.data ?? []).filter((p) => !s || p.passenger_name.toUpperCase().includes(s) || p.pnr.toUpperCase().includes(s) || p.seat.toUpperCase() === s);
  }, [list.data, q]);
  const mine = (assignments.data ?? []).filter((a) => a.flight_uid === id).sort((a, b) => Number(b.is_purser) - Number(a.is_purser) || (a.zone_from ?? 0) - (b.zone_from ?? 0));

  if (flights.isLoading || flights.isPlaceholderData) return <Card><Empty>불러오는 중…</Empty></Card>;
  if (!f) return <Card><Empty>운항편을 찾을 수 없습니다. <Link className="font-bold text-blue hover:underline" to="/flights">운항편 목록으로</Link></Empty></Card>;

  const zDep = (f.origin && tz[f.origin]) || 'Asia/Seoul';
  const zArr = (f.destination && tz[f.destination]) || 'Asia/Seoul';
  const confirmed = (list.data ?? []).filter((p) => p.status === 'confirmed').length;
  const cancelled = (list.data ?? []).filter((p) => p.status === 'cancelled').length;
  const booked = summary?.confirmed ?? 0;
  const pct = Math.min(100, (booked / TOTAL_SEATS) * 100);

  const late = f.status === 'scheduled' ? delayMinutes(f.dep_time, f.sched_dep_time) : 0;

  async function act(kind: 'start' | 'end' | 'cancel' | 'restore' | 'delete') {
    const name = `${f!.flight_no} ${dateLabel(f!.flight_date)}`;
    if (kind === 'cancel' && !(await confirm('결항 처리', `${name} 운항편을 결항 처리할까요?\n예약 ${booked}건은 그대로 남고, 승객은 고객 앱에서 다른 편으로 변경하거나 취소할 수 있습니다.`, '결항 처리', true))) return;
    if (kind === 'delete' && !(await confirm('운항편 삭제', `${name} 운항편을 삭제할까요? 되돌릴 수 없습니다.\n취소된 예약 기록이 있으면 함께 지워집니다.`, '삭제', true))) return;
    if (kind === 'restore' && !(await confirm('결항 취소', `${name} 결항을 취소하고 다시 예정으로 돌릴까요?`, '결항 취소'))) return;
    if (kind === 'start' && !(await confirm('비행 시작', `${name} 비행을 시작할까요?\n승객이 기내 서비스를 요청할 수 있게 됩니다.`, '비행 시작'))) return;
    if (kind === 'end' && !(await confirm('비행 종료', `${name} 비행을 종료할까요?\n승객이 더 이상 요청을 보낼 수 없습니다.`, '비행 종료', true))) return;
    try {
      if (kind === 'start') await ops.startFlight.mutateAsync(f!);
      if (kind === 'end') await ops.endFlight.mutateAsync(f!.id);
      if (kind === 'cancel') await ops.cancelFlight.mutateAsync(f!.id);
      if (kind === 'restore') await ops.restoreFlight.mutateAsync(f!.id);
      if (kind === 'delete') {
        await ops.deleteFlight.mutateAsync(f!.id);
        toast('삭제했습니다.');
        navigate('/flights');
        return;
      }
      toast({ start: '비행을 시작했습니다.', end: '비행을 종료했습니다.', cancel: '결항 처리했습니다.', restore: '결항을 취소했습니다.' }[kind]);
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  const goFlight = (fid: string) => navigate(`/flights/${fid}`);
  const bizBooked = (list.data ?? []).filter((p) => p.status === 'confirmed' && seatRow(p.seat) <= 6).length;
  const CrewCard = () => (
          <Card className="px-4 py-3">
            <div className="flex items-center gap-3">
              <div className="text-sm font-extrabold text-navy">승무원</div>
              <span className="text-xs font-bold text-muted">{mine.length}명</span>
              {f.status !== 'cancelled' && <Button className="ml-auto" onClick={() => setCrewOpen(true)}>승무원 편성</Button>}
            </div>
            {mine.length === 0
              ? <p className="mt-2 text-sm font-bold text-[#A35F00]">편성된 승무원이 없습니다.</p>
              : (
                <ul className="mt-2 flex flex-col gap-1 text-sm">
                  {mine.map((a) => {
                    const c = crew.find((x) => x.user_id === a.user_id);
                    return (
                      <li key={a.id} className="flex items-center gap-2">
                        <span className="w-4 text-gold">{a.is_purser ? '★' : ''}</span>
                        <span className="font-bold">{c?.display_name ?? '?'}</span>
                        <span className="num text-muted">({c?.crew_id})</span>
                        {a.is_purser && <Badge tone="gold">사무장</Badge>}
                        <span className="num ml-auto text-muted">{zoneLabel(a.zone_from, a.zone_to)}</span>
                      </li>
                    );
                  })}
                </ul>
              )}
          </Card>
  );

  return (
    <div className="flex flex-col gap-4">
      <Card className="flex flex-wrap items-center gap-x-8 gap-y-3 px-5 py-4">
        <div className="flex items-center gap-3">
          <span className="text-[26px] font-extrabold tracking-tight text-navy">{f.flight_no}</span>
          <StatusBadge f={f} />
        </div>
        <div className="text-sm">
          <div className="font-bold">{f.origin ? `${airportLabel(f.origin)} → ${airportLabel(f.destination)}` : '스케줄 없음'}</div>
          <div className="num text-muted">{dateLabel(f.flight_date)}</div>
        </div>
        {f.dep_time && (
          <div className="num text-sm">
            <div className="text-xs font-extrabold text-muted">출발 → 도착 (현지)</div>
            {late > 0 && f.sched_dep_time ? (
              <span className="inline-flex flex-wrap items-center gap-1.5">
                <s className="text-muted" title="처음 정한 출발">{localTime(f.sched_dep_time, zDep)}</s>
                <span className="text-muted">→</span>
                <b className="text-[#A35F00]">{localTime(f.dep_time, zDep)}</b>
                {f.arr_time && <span>→ {localTime(f.arr_time, zArr)}</span>}
                <Badge tone="orange">지연 {durationLabel(late)}</Badge>
              </span>
            ) : (
              <span className="font-bold">{localTime(f.dep_time, zDep)}{f.arr_time ? ` → ${localTime(f.arr_time, zArr)}` : ''}</span>
            )}
          </div>
        )}
        <div className="num text-sm"><div className="text-xs font-extrabold text-muted">기체</div>{f.tail_no}{model ? ` · ${model}` : ''}</div>
        <div className="ml-auto flex flex-wrap gap-2">
          {f.status !== 'cancelled' && <Button onClick={() => setCrewOpen(true)}>승무원 편성</Button>}
          {f.status === 'scheduled' && <Button onClick={() => setEditing(true)}>수정</Button>}
          {f.status === 'scheduled' && <Button variant="primary" onClick={() => act('start')}>비행 시작</Button>}
          {f.status === 'active' && <Button variant="danger" onClick={() => act('end')}>비행 종료</Button>}
          {f.status === 'scheduled' && <Button variant="danger" onClick={() => act('cancel')}>결항 처리</Button>}
          {f.status === 'cancelled' && <Button onClick={() => act('restore')}>결항 취소</Button>}
          {(f.status === 'scheduled' || f.status === 'cancelled') && booked === 0 && <Button variant="danger" onClick={() => act('delete')}>삭제</Button>}
        </div>
      </Card>

      {f.status === 'cancelled' && (
        <div className="rounded-xl bg-[#FDECEC] px-4 py-3 text-sm font-bold text-danger">
          결항된 운항편입니다. 승객이 고객 앱에서 다른 편으로 변경하거나 예약을 취소할 수 있습니다. 처리 대기 {summary?.pending ?? 0}건.
        </div>
      )}

      {/* 5칸 격자 (v4.9): 위 숫자 박스 5개와 아래 좌석 배치도(2칸)·명단(3칸)의 세로선이 맞도록, 모든 박스 높이·간격 같게 */}
      <div className="grid auto-rows-fr grid-cols-2 gap-3 lg:grid-cols-5">
        <Stat label="예약 좌석" value={`${booked} / ${TOTAL_SEATS}석`}>
          <div className="mt-1.5 h-1.5 rounded-full bg-line"><div className="h-1.5 rounded-full bg-gold" style={{ width: `${pct}%` }} /></div>
          <div className="mt-1 text-xs font-bold text-muted">예약률 {Math.round(pct)}%</div>
        </Stat>
        <Stat label="비즈니스석 (1~6열)" value={`${bizBooked} / ${BIZ_SEATS}석`}>
          <div className="mt-1.5 text-xs text-muted">일반석 {booked - bizBooked} / {TOTAL_SEATS - BIZ_SEATS}석</div>
        </Stat>
        <Stat label="매출" value={won(summary?.revenue ?? 0)}>
          <div className="mt-1.5 text-xs text-muted">일반석 {won(f.price)} · 비즈니스 {won(f.business_price ?? (f.price ?? 0) * 3)}</div>
        </Stat>
        <Stat label="취소" value={`${summary?.cancelled ?? 0}건`}>
          <div className="mt-1.5 text-xs text-muted">승객이 취소한 예약</div>
        </Stat>
        {f.status === 'cancelled'
          ? <Stat label="처리 대기" value={`${summary?.pending ?? 0}건`} warn={(summary?.pending ?? 0) > 0}><div className="mt-1.5 text-xs text-muted">변경·취소 안 한 결항 예약</div></Stat>
          : <Stat label="다른 편에서 변경해 옴" value={`${summary?.rebooked_in ?? 0}건`}><div className="mt-1.5 text-xs text-muted">결항·승객 변경으로 옮겨 옴</div></Stat>}
      </div>

      <div className="grid gap-3 lg:grid-cols-5">
        <Card className="overflow-x-auto px-4 py-3 lg:col-span-2">
          <div className="text-sm font-extrabold text-navy">좌석 배치도</div>
          <div className="flex justify-center"><SeatMap taken={taken.data ?? new Set()} names={names} /></div>
        </Card>
        <div className="flex min-w-0 flex-col gap-3 lg:col-span-3">
          <CrewCard />
          <Card className="flex min-h-0 flex-1 flex-col px-4 py-3">
            <div className="flex flex-wrap items-center gap-3">
              <div className="text-sm font-extrabold text-navy">탑승객 명단</div>
              <span className="text-xs font-bold text-muted">확정 {confirmed} · 취소 {cancelled}</span>
              <input className={`${inputClass} ml-auto w-56`} value={q} onChange={(e) => setQ(e.target.value)} placeholder="이름·예약번호·좌석" aria-label="명단 검색" />
            </div>
            <div className="mt-3 min-h-0 flex-1 overflow-auto lg:max-h-[1200px]">
            <table className="w-full min-w-[640px] text-sm [&_td]:whitespace-nowrap">
              <thead className="sticky top-0 z-[1]">
                <tr className="bg-panel text-left text-xs font-extrabold text-muted">
                  {['좌석', '이름', '예약번호', '구매 시각', '상태', '변경 전 편'].map((h) => <th key={h} className="px-3 py-2">{h}</th>)}
                </tr>
              </thead>
              <tbody>
                {shown.map((p) => (
                  <tr key={`${p.pnr}-${p.status}`} className={`h-10 border-t border-line ${p.status !== 'confirmed' ? 'text-muted' : ''}`}>
                    <td className="num px-3 font-extrabold text-navy">{p.seat}{seatRow(p.seat) <= 6 && <span className="ml-1 text-[10px] font-extrabold text-[#8A6116]">BIZ</span>}</td>
                    <td className="px-3">{p.passenger_name}</td>
                    <td className="num px-3">{p.pnr}</td>
                    <td className="num px-3">{stampKst(p.created_at)}</td>
                    <td className="px-3">
                      {p.status === 'confirmed' && <Badge tone="green">확정</Badge>}
                      {p.status === 'cancelled' && <Badge tone="gray">취소</Badge>}
                      {p.status === 'rebooked' && p.rebooked_to && (
                        <button type="button" onClick={() => goFlight(p.rebooked_to!)}><Badge tone="blue">변경됨 → {flightLabel(p.rebooked_to)}</Badge></button>
                      )}
                    </td>
                    <td className="px-3">
                      {p.rebooked_from ? <button type="button" className="hover:underline" onClick={() => goFlight(p.rebooked_from!)}>{flightLabel(p.rebooked_from)}에서</button> : ''}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
            </div>
            {list.isLoading && <Empty>불러오는 중…</Empty>}
            {!list.isLoading && (list.data ?? []).length === 0 && <Empty>이 편의 예약이 없습니다.</Empty>}
            {!list.isLoading && (list.data ?? []).length > 0 && shown.length === 0 && <Empty>검색에 맞는 탑승객이 없습니다.</Empty>}
          </Card>

        </div>
      </div>

      {crewOpen && <FlightCrewDialog flight={f} onClose={() => setCrewOpen(false)} />}
      <EditFlightDialog flight={editing ? f : null} onClose={() => setEditing(false)} />
      {confirmNode}
    </div>
  );
}

const BIZ_SEATS = 36; // 비즈니스 1~6열 × 6석 (cabin_layout)
const seatRow = (seat: string) => parseInt(seat, 10);

function Stat({ label, value, warn, children }: { label: string; value: string; warn?: boolean; children?: React.ReactNode }) {
  return (
    <Card className="h-full px-4 py-3">
      <div className="text-xs font-extrabold text-muted">{label}</div>
      <div className={`num mt-1 text-xl font-extrabold ${warn ? 'text-warn' : 'text-navy'}`}>{value}</div>
      {children}
    </Card>
  );
}
