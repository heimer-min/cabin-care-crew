import { useMemo, useState } from 'react';
import { useAirports, useAssignments, useCrew, useOps } from '../lib/api';
import { errorText } from '../lib/errors';
import { addDays, dateLabel, localTime } from '../lib/time';
import type { Assignment, Flight } from '../lib/types';
import { FIRST_ROW, LAST_ROW, splitZones } from '../lib/zones';
import { Badge, Button, Dialog, inputClass, useToast } from './ui';

// UI_SPEC 6.9 배치 대화상자 — 바꿀 때마다 바로 저장

export function FlightCrewDialog({ flight: f, onClose }: { flight: Flight; onClose: () => void }) {
  const assignments = useAssignments(f.flight_date, f.flight_date);
  const nearby = useAssignments(addDays(f.flight_date, -1), addDays(f.flight_date, 1));
  const crew = useCrew().data ?? [];
  const tz = useAirports().data ?? {};
  const ops = useOps();
  const toast = useToast();
  const [pick, setPick] = useState('');

  const mine = useMemo(
    () => (assignments.data ?? []).filter((a) => a.flight_uid === f.id).sort((a, b) => (a.zone_from ?? 0) - (b.zone_from ?? 0)),
    [assignments.data, f.id],
  );
  const name = (uid: string) => crew.find((c) => c.user_id === uid);

  // 같은 시간에 다른 편에 배치된 승무원 (추가 목록에서 선택 불가)
  const busy = useMemo(() => {
    const s = new Set<string>();
    if (!f.dep_time || !f.arr_time) return s;
    for (const a of nearby.data ?? []) {
      const g = a.flight;
      if (a.flight_uid === f.id || !g.dep_time || !g.arr_time || !['scheduled', 'active'].includes(g.status)) continue;
      if (g.dep_time < f.arr_time && g.arr_time > f.dep_time) s.add(a.user_id);
    }
    return s;
  }, [nearby.data, f]);

  const candidates = crew.filter((c) => c.status === 'active' && !mine.some((a) => a.user_id === c.user_id));

  async function run(p: Promise<unknown>, done = '저장했습니다.') {
    try {
      await p;
      toast(done);
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  async function autoSplit() {
    const zones = splitZones(mine.length);
    // 겹침 검사를 피하려고 먼저 모두 비우고 나서 순서대로 채운다
    try {
      for (const a of mine) if (a.zone_from != null) await ops.setZone.mutateAsync({ id: a.id, zoneFrom: null, zoneTo: null });
      for (let i = 0; i < mine.length; i++) await ops.setZone.mutateAsync({ id: mine[i].id, zoneFrom: zones[i][0], zoneTo: zones[i][1] });
      toast('구역을 나눴습니다.');
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  const z = (f.origin && tz[f.origin]) || 'Asia/Seoul';
  const zArr = (f.destination && tz[f.destination]) || 'Asia/Seoul';
  const editable = f.status === 'scheduled' || f.status === 'active';

  return (
    <Dialog open title={`${f.flight_no} ${dateLabel(f.flight_date)} 승무원 배치`} onClose={onClose} width={640}
      footer={<Button variant="primary" onClick={onClose}>닫기</Button>}>
      <p className="mb-4 text-sm text-muted">
        {f.origin}→{f.destination}
        {f.dep_time && f.arr_time ? ` ${localTime(f.dep_time, z)}–${localTime(f.arr_time, zArr)}` : ''} · {f.tail_no} · 좌석 {FIRST_ROW}–{LAST_ROW}열
        {!editable && <> · <Badge tone="gray">종료·결항된 편은 바꿀 수 없습니다</Badge></>}
      </p>
      <div className="flex flex-col gap-2">
        {mine.length === 0 && <p className="rounded-xl bg-panel px-4 py-3 text-sm text-muted">아직 배치된 승무원이 없습니다.</p>}
        {mine.map((a) => (
          <AssignmentRow key={`${a.id}-${a.zone_from}-${a.zone_to}`} a={a} label={name(a.user_id)} disabled={!editable}
            onPurser={() => run(ops.setPurser.mutateAsync({ flightUid: f.id, userId: a.user_id }), '사무장을 정했습니다.')}
            onZone={(from, to) => run(ops.setZone.mutateAsync({ id: a.id, zoneFrom: from, zoneTo: to }))}
            onRemove={() => run(ops.removeAssignment.mutateAsync(a.id), '뺐습니다.')} />
        ))}
      </div>
      {editable && (
        <div className="mt-4 flex flex-wrap items-center gap-2 border-t border-line pt-4">
          <select className={`${inputClass} min-w-56`} value={pick} onChange={(e) => setPick(e.target.value)} aria-label="승무원 추가">
            <option value="">승무원 추가…</option>
            {candidates.map((c) => (
              <option key={c.user_id} value={c.user_id} disabled={busy.has(c.user_id)}>
                {c.display_name} ({c.crew_id}){c.rank === 'purser' ? ' · 사무장' : ''}{busy.has(c.user_id) ? ' (다른 편과 겹침)' : ''}
              </option>
            ))}
          </select>
          <Button variant="primary" disabled={!pick || ops.addAssignment.isPending}
            onClick={() => run(ops.addAssignment.mutateAsync({ flightUid: f.id, userId: pick, zoneFrom: null, zoneTo: null }).then(() => setPick('')), '추가했습니다.')}>
            추가
          </Button>
          <Button className="ml-auto" disabled={mine.length === 0} onClick={autoSplit}>구역 자동 나누기</Button>
        </div>
      )}
    </Dialog>
  );
}

function AssignmentRow({ a, label, disabled, onPurser, onZone, onRemove }: {
  a: Assignment; label?: { display_name: string; crew_id: string; status: string }; disabled: boolean;
  onPurser: () => void; onZone: (from: number | null, to: number | null) => void; onRemove: () => void;
}) {
  const [from, setFrom] = useState(a.zone_from?.toString() ?? '');
  const [to, setTo] = useState(a.zone_to?.toString() ?? '');
  const num = (v: string) => (v.trim() === '' ? null : Number(v));
  const changed = num(from) !== a.zone_from || num(to) !== a.zone_to;
  return (
    <div className="flex flex-wrap items-center gap-3 rounded-xl border border-line px-3 py-2">
      <span className="min-w-40 font-bold">
        {label ? `${label.display_name} (${label.crew_id})` : a.user_id.slice(0, 8)}
        {label && label.status !== 'active' && <> <Badge tone="orange">{label.status === 'leave' ? '휴가' : '병가'}</Badge></>}
      </span>
      <label className="flex items-center gap-1.5 text-sm font-bold text-muted">
        <input type="radio" name={`purser-${a.flight_uid}`} checked={a.is_purser} disabled={disabled} onChange={onPurser} /> 사무장
      </label>
      <span className="flex items-center gap-1 text-sm">
        <input className={`${inputClass} w-16`} inputMode="numeric" value={from} disabled={disabled} onChange={(e) => setFrom(e.target.value.replace(/\D/g, ''))} placeholder="시작" aria-label="시작 열" />
        –
        <input className={`${inputClass} w-16`} inputMode="numeric" value={to} disabled={disabled} onChange={(e) => setTo(e.target.value.replace(/\D/g, ''))} placeholder="끝" aria-label="끝 열" />
        열
      </span>
      {changed && !disabled && <Button onClick={() => onZone(num(from), num(to))}>구역 저장</Button>}
      {!disabled && <Button variant="danger" className="ml-auto" onClick={onRemove}>빼기</Button>}
    </div>
  );
}

