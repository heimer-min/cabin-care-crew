import { useMemo, useState } from 'react';
import { useNavigate, useSearchParams } from 'react-router';
import { useAirports, useBookingSummary, useFlights, usePassengerList, usePending, useTakenSeats } from '../lib/api';
import { TOTAL_SEATS } from '../lib/shared';
import { dateLabel, localTime, stampKst, todayKst, won } from '../lib/time';
import { Badge, Button, Card, Empty, Field, inputClass } from '../components/ui';
import { SeatMap } from '../components/SeatMap';

// UI_SPEC 6.10 예매 현황

/** 'KE901-20261119' → 'KE901 11/19 (목)' */
const flightLabel = (id: string) => {
  const m = id.match(/^(.+)-(\d{4})(\d{2})(\d{2})$/);
  return m ? `${m[1]} ${dateLabel(`${m[2]}-${m[3]}-${m[4]}`)}` : id;
};

export function BookingsPage() {
  const [params, setParams] = useSearchParams();
  const navigate = useNavigate();
  const flightId = params.get('flight');
  const fromId = flightId?.match(/-(\d{4})(\d{2})(\d{2})$/);
  const [date, setDate] = useState(fromId ? `${fromId[1]}-${fromId[2]}-${fromId[3]}` : todayKst());
  const [reveal, setReveal] = useState(false);
  const [showPending, setShowPending] = useState(false);

  const flights = useFlights(date, date);
  const tz = useAirports().data ?? {};
  const pending = usePending();
  const flight = flights.data?.find((f) => f.id === flightId) ?? null;
  const summary = useBookingSummary(flightId);
  const taken = useTakenSeats(flightId);
  const list = usePassengerList(flightId, reveal);

  const names = useMemo(() => {
    const m: Record<string, string> = {};
    for (const p of list.data ?? []) if (p.status === 'confirmed') m[p.seat] = p.passenger_name;
    return m;
  }, [list.data]);

  const pick = (id: string) => {
    setReveal(false);
    setParams(id ? { flight: id } : {});
  };
  const s = summary.data;
  const nPending = (pending.data ?? []).reduce((n, p) => n + p.pending, 0);
  const dep = (iso: string | null, ap: string | null) => (iso && ap ? localTime(iso, tz[ap] ?? 'Asia/Seoul') : '');

  return (
    <div className="flex flex-col gap-4">
      <div className="flex flex-wrap items-end gap-3">
        <Field label="날짜"><input type="date" className={inputClass} value={date} onChange={(e) => { if (e.target.value) { setDate(e.target.value); pick(''); } }} /></Field>
        <Field label="운항편">
          <select className={`${inputClass} min-w-64`} value={flightId ?? ''} onChange={(e) => pick(e.target.value)}>
            <option value="">운항편 선택…</option>
            {(flights.data ?? []).map((f) => (
              <option key={f.id} value={f.id}>{f.flight_no} {dep(f.dep_time, f.origin)} {f.origin ?? ''}{f.origin ? '→' : ''}{f.destination ?? ''}{f.status === 'cancelled' ? ' (결항)' : ''}</option>
            ))}
          </select>
        </Field>
        <button type="button" className="ml-auto" onClick={() => setShowPending((v) => !v)}>
          {nPending ? <Badge tone="orange">결항편 처리 대기 {nPending}건 {showPending ? '▴' : '▾'}</Badge> : <Badge tone="green">처리 대기 없음</Badge>}
        </button>
      </div>

      {showPending && nPending > 0 && (
        <Card className="px-4 py-3">
          <ul className="flex flex-col gap-1 text-sm">
            {pending.data!.map((p) => (
              <li key={p.flight_uid}>
                <button type="button" className="font-bold text-[#A35F00] hover:underline" onClick={() => { setDate(p.flight_date); pick(p.flight_uid); }}>
                  {p.flight_no} {dateLabel(p.flight_date)} · 대기 {p.pending}건
                </button>
              </li>
            ))}
          </ul>
        </Card>
      )}

      {!flightId && <Card><Empty>날짜와 운항편을 고르세요. 운항편 화면의 ⋯ 메뉴 → 예매 현황으로도 올 수 있습니다.</Empty></Card>}

      {flightId && (
        <>
          {flight?.status === 'cancelled' && (
            <div className="rounded-xl bg-[#FDECEC] px-4 py-3 text-sm font-bold text-danger">
              결항된 운항편입니다. 승객이 고객 앱에서 다른 편으로 변경하거나 예약을 취소할 수 있습니다. 처리 대기 {s?.pending ?? 0}건.
            </div>
          )}
          <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
            <Stat label="판매" value={`${s?.confirmed ?? 0} / ${TOTAL_SEATS}석`}>
              <div className="mt-2 h-1.5 rounded-full bg-line"><div className="h-1.5 rounded-full bg-gold" style={{ width: `${Math.min(100, ((s?.confirmed ?? 0) / TOTAL_SEATS) * 100)}%` }} /></div>
            </Stat>
            <Stat label="매출" value={won(s?.revenue ?? 0)} />
            <Stat label="취소" value={`${s?.cancelled ?? 0}건`} />
            {flight?.status === 'cancelled'
              ? <Stat label="처리 대기" value={`${s?.pending ?? 0}건`} warn={(s?.pending ?? 0) > 0} />
              : <Stat label="다른 편에서 변경해 옴" value={`${s?.rebooked_in ?? 0}건`} />}
          </div>

          <div className="grid gap-4 lg:grid-cols-[auto_1fr]">
            <Card className="px-4 py-3">
              <div className="text-sm font-extrabold text-navy">좌석 배치도</div>
              <SeatMap taken={taken.data ?? new Set()} names={reveal ? names : undefined} />
            </Card>
            <Card className="overflow-x-auto px-4 py-3">
              <div className="flex flex-wrap items-center gap-3">
                <div className="text-sm font-extrabold text-navy">탑승객 명단</div>
                {!reveal && <Button onClick={() => setReveal(true)}>탑승객 명단 보기</Button>}
                <span className="text-xs text-muted">명단을 열면 열람 기록이 남습니다(개인정보).</span>
              </div>
              {reveal && (
                <table className="mt-3 w-full min-w-[640px] text-sm [&_td]:whitespace-nowrap">
                  <thead>
                    <tr className="bg-panel text-left text-xs font-extrabold text-muted">
                      {['좌석', '이름', '예약번호', '구매 시각', '상태', '변경 전 편'].map((h) => <th key={h} className="px-3 py-2">{h}</th>)}
                    </tr>
                  </thead>
                  <tbody>
                    {(list.data ?? []).map((p) => (
                      <tr key={`${p.pnr}-${p.status}`} className={`h-10 border-t border-line ${p.status !== 'confirmed' ? 'text-muted' : ''}`}>
                        <td className="num px-3 font-extrabold text-navy">{p.seat}</td>
                        <td className="px-3">{p.passenger_name}</td>
                        <td className="num px-3">{p.pnr}</td>
                        <td className="num px-3">{stampKst(p.created_at)}</td>
                        <td className="px-3">
                          {p.status === 'confirmed' && <Badge tone="green">확정</Badge>}
                          {p.status === 'cancelled' && <Badge tone="gray">취소</Badge>}
                          {p.status === 'rebooked' && p.rebooked_to && (
                            <button type="button" onClick={() => { const m = p.rebooked_to!.match(/-(\d{4})(\d{2})(\d{2})$/); if (m) setDate(`${m[1]}-${m[2]}-${m[3]}`); pick(p.rebooked_to!); }}>
                              <Badge tone="blue">변경됨 → {flightLabel(p.rebooked_to)}</Badge>
                            </button>
                          )}
                        </td>
                        <td className="px-3">{p.rebooked_from ? `${flightLabel(p.rebooked_from)}에서` : ''}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              )}
              {reveal && list.isLoading && <Empty>불러오는 중…</Empty>}
              {reveal && !list.isLoading && (list.data ?? []).length === 0 && <Empty>이 편의 예약이 없습니다.</Empty>}
            </Card>
          </div>
          <div><Button onClick={() => navigate('/flights')}>← 운항편</Button></div>
        </>
      )}
    </div>
  );
}

function Stat({ label, value, warn, children }: { label: string; value: string; warn?: boolean; children?: React.ReactNode }) {
  return (
    <Card className="px-4 py-3">
      <div className="text-xs font-extrabold text-muted">{label}</div>
      <div className={`num mt-1 text-xl font-extrabold ${warn ? 'text-warn' : 'text-navy'}`}>{value}</div>
      {children}
    </Card>
  );
}
