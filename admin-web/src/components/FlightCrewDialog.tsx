import { useMemo, useState } from 'react';
import { useAirports, useAssignments, useCrew, useOps } from '../lib/api';
import { changeCount, draftProblem, fromSaved, overlaps, toSaved, uncovered, zoneOf, type DraftRow } from '../lib/crewDraft';
import { errorText } from '../lib/errors';
import { addDays, dateLabel, localTime } from '../lib/time';
import type { CrewProfile, Flight } from '../lib/types';
import { CABIN_ROWS, FIRST_ROW, LAST_ROW, splitZones } from '../lib/zones';
import { Badge, Button, Dialog, inputClass, useConfirm, useToast } from './ui';

// UI_SPEC 6.9 승무원 편성 대화상자 — 다 고친 뒤 [저장] 한 번 (서버 admin_save_flight_crew, 한 거래)

export function FlightCrewDialog({ flight: f, onClose }: { flight: Flight; onClose: () => void }) {
  const assignments = useAssignments(f.flight_date, f.flight_date);
  const saved = useMemo(
    () => (assignments.data ?? []).filter((a) => a.flight_uid === f.id).sort((a, b) => (a.zone_from ?? 0) - (b.zone_from ?? 0)),
    [assignments.data, f.id],
  );
  // 다른 날짜의 예전 값(placeholder)으로 초안을 만들면 저장 때 배치가 빠질 수 있음 → 이 날짜 값이 올 때까지 기다림
  if (assignments.isLoading || assignments.isPlaceholderData) return <Dialog open title={`${f.flight_no} ${dateLabel(f.flight_date)} 승무원 편성`} onClose={onClose}><p className="text-sm text-muted">불러오는 중…</p></Dialog>;
  return <Editor key={saved.map((a) => `${a.id}${a.zone_from}${a.zone_to}${a.is_purser}`).join()} flight={f} saved={saved} onClose={onClose} />;
}

function Editor({ flight: f, saved, onClose }: { flight: Flight; saved: { user_id: string; is_purser: boolean; zone_from: number | null; zone_to: number | null }[]; onClose: () => void }) {
  const nearby = useAssignments(addDays(f.flight_date, -1), addDays(f.flight_date, 1));
  const crew = useCrew().data ?? [];
  const tz = useAirports().data ?? {};
  const ops = useOps();
  const toast = useToast();
  const { confirm, confirmNode } = useConfirm();
  const [rows, setRows] = useState<DraftRow[]>(() => fromSaved(saved));
  const [pick, setPick] = useState('');

  const person = (uid: string) => crew.find((c) => c.user_id === uid);
  const editable = f.status === 'scheduled' || f.status === 'active';
  const changes = changeCount(saved, rows);
  const problem = draftProblem(rows);
  const over = overlaps(rows);
  const gaps = uncovered(rows);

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
  const candidates = crew.filter((c) => c.status === 'active' && !rows.some((r) => r.user_id === c.user_id));

  const set = (uid: string, p: Partial<DraftRow>) => setRows((rs) => rs.map((r) => (r.user_id === uid ? { ...r, ...p } : r)));
  const setPurser = (uid: string) => setRows((rs) => rs.map((r) => ({ ...r, is_purser: r.user_id === uid })));
  const autoSplit = () => {
    const z = splitZones(rows.length);
    setRows((rs) => [...rs].sort((a, b) => Number(b.is_purser) - Number(a.is_purser)).map((r, i) => ({ ...r, from: String(z[i][0]), to: String(z[i][1]) })));
  };

  async function close() {
    if (changes > 0 && !(await confirm('편성 닫기', '저장하지 않은 변경이 있습니다. 닫을까요?', '닫기', true))) return;
    onClose();
  }

  async function save() {
    try {
      await ops.saveFlightCrew.mutateAsync({ flightUid: f.id, crew: toSaved(rows) });
      toast('편성을 저장했습니다.');
      onClose();
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  const z = (f.origin && tz[f.origin]) || 'Asia/Seoul';
  const zArr = (f.destination && tz[f.destination]) || 'Asia/Seoul';
  const short = (uid: string) => person(uid)?.display_name.slice(-2) ?? '?';

  return (
    <Dialog open title={`${f.flight_no} ${dateLabel(f.flight_date)} 승무원 편성`} onClose={close} width={680}
      footer={editable ? (
        <div className="flex w-full items-center gap-2">
          <span className={`mr-auto text-sm font-bold ${problem ? 'text-danger' : 'text-muted'}`}>{problem ?? (changes ? `바뀐 내용 ${changes}건` : '바뀐 내용 없음')}</span>
          <Button onClick={close}>취소</Button>
          <Button variant="primary" disabled={!!problem || changes === 0 || ops.saveFlightCrew.isPending} onClick={save}>저장</Button>
        </div>
      ) : <Button variant="primary" onClick={onClose}>닫기</Button>}>
      <p className="mb-4 text-sm text-muted">
        {f.origin}→{f.destination}
        {f.dep_time && f.arr_time ? ` ${localTime(f.dep_time, z)}–${localTime(f.arr_time, zArr)}` : ''} · {f.tail_no} · 좌석 {FIRST_ROW}–{LAST_ROW}열
        {!editable && <> · <Badge tone="gray">종료·결항된 편은 바꿀 수 없습니다</Badge></>}
      </p>

      <ZoneMap rows={rows} label={short} />
      <p className={`mt-1.5 mb-4 text-xs font-bold ${gaps.length ? 'text-[#A35F00]' : 'text-[#21653F]'}`}>
        {rows.length === 0 ? '아직 편성된 승무원이 없습니다.' : gaps.length ? `담당 없는 열: ${gaps.map(([a, b]) => (a === b ? `${a}` : `${a}–${b}`)).join(', ')}` : '모든 열에 담당이 있습니다'}
      </p>

      <div className="flex flex-col gap-2">
        {rows.map((r) => {
          const p = person(r.user_id);
          const o = over[r.user_id];
          const bad = !zoneOf(r);
          return (
            <div key={r.user_id} className={`flex flex-wrap items-center gap-3 rounded-xl border px-3 py-2 ${o || bad ? 'border-danger bg-[#FFF7F7]' : 'border-line'}`}>
              <span className="min-w-40 font-bold">
                {p ? `${p.display_name} (${p.crew_id})` : r.user_id.slice(0, 8)}
                {p && p.status !== 'active' && <> <Badge tone="orange">{p.status === 'leave' ? '휴가' : '병가'}</Badge></>}
              </span>
              <label className="flex items-center gap-1.5 text-sm font-bold text-muted">
                <input type="radio" name={`purser-${f.id}`} checked={r.is_purser} disabled={!editable} onChange={() => setPurser(r.user_id)} /> 사무장
              </label>
              <span className="flex items-center gap-1 text-sm">
                <input className={`${inputClass} w-16`} inputMode="numeric" value={r.from} disabled={!editable} onChange={(e) => set(r.user_id, { from: e.target.value.replace(/\D/g, '') })} placeholder="시작" aria-label="시작 열" />
                –
                <input className={`${inputClass} w-16`} inputMode="numeric" value={r.to} disabled={!editable} onChange={(e) => set(r.user_id, { to: e.target.value.replace(/\D/g, '') })} placeholder="끝" aria-label="끝 열" />
                열
              </span>
              {r.from === '' && r.to === '' && <span className="text-xs font-bold text-muted">전체 좌석</span>}
              {o && <span className="text-xs font-bold text-danger">{o.map((x) => `${person(x.with)?.display_name ?? '?'}과 ${x.from}–${x.to}열 겹침`).join(', ')}</span>}
              {editable && <Button variant="danger" className="ml-auto" onClick={() => setRows((rs) => rs.filter((x) => x.user_id !== r.user_id))}>빼기</Button>}
            </div>
          );
        })}
      </div>

      {editable && (
        <div className="mt-4 flex flex-wrap items-center gap-2 border-t border-line pt-4">
          <select className={`${inputClass} min-w-56`} value={pick} onChange={(e) => setPick(e.target.value)} aria-label="승무원 추가">
            <option value="">승무원 추가…</option>
            {candidates.map((c: CrewProfile) => (
              <option key={c.user_id} value={c.user_id} disabled={busy.has(c.user_id)}>
                {c.display_name} ({c.crew_id}){c.rank === 'purser' ? ' · 사무장' : ''}{busy.has(c.user_id) ? ' (다른 편과 겹침)' : ''}
              </option>
            ))}
          </select>
          <Button disabled={!pick} onClick={() => { setRows((rs) => [...rs, { user_id: pick, is_purser: rs.length === 0 && person(pick)?.rank === 'purser', from: '', to: '' }]); setPick(''); }}>추가</Button>
          <Button className="ml-auto" disabled={rows.length === 0} onClick={autoSplit}>구역 자동 나누기</Button>
        </div>
      )}
      {confirmNode}
    </Dialog>
  );
}

/** 좌석 열 1–48 가로 띠: 승무원 구간(navy/blue 번갈아), 겹침 빨강, 빈 열 회색 빗금 */
function ZoneMap({ rows, label }: { rows: DraftRow[]; label: (uid: string) => string }) {
  const zoned = rows.map((r) => ({ r, z: zoneOf(r) })).filter((x) => x.z && x.z.from != null).sort((a, b) => a.z!.from! - b.z!.from!);
  const owner = (row: number) => zoned.filter((x) => x.z!.from! <= row && row <= x.z!.to!);
  const allSeats = rows.some((r) => r.from === '' && r.to === '');
  const n = CABIN_ROWS.length;
  return (
    <div>
      <div className="relative flex h-9 overflow-hidden rounded-lg border border-line" role="img" aria-label="구역 지도">
        {CABIN_ROWS.map((row) => {
          const o = owner(row);
          const idx = o.length === 1 ? zoned.indexOf(o[0]) : -1;
          const bg = o.length > 1 ? 'bg-danger' : o.length === 1 ? (idx % 2 ? 'bg-[#4A7FAE]' : 'bg-navy') : allSeats ? 'bg-[#DCE6F0]' : 'bg-[repeating-linear-gradient(45deg,#E6EBF0_0_3px,#F6F9FC_3px_6px)]';
          return (
            <div key={row} title={`${row}열${o.length ? ` · ${o.map((x) => label(x.r.user_id)).join(', ')}` : ' · 담당 없음'}`}
              className={`flex-1 border-r border-white/30 last:border-r-0 ${bg}`} />
          );
        })}
        {/* 이름은 칸 위에 따로 (칸이 좁아도 가려지지 않게) */}
        {zoned.map((x) => {
          const i = CABIN_ROWS.indexOf(x.z!.from!);
          return i < 0 ? null : (
            <span key={x.r.user_id} className="pointer-events-none absolute top-1/2 -translate-y-1/2 pl-1.5 text-[11px] font-extrabold whitespace-nowrap text-white"
              style={{ left: `${(i / n) * 100}%` }}>{label(x.r.user_id)} <span className="num font-bold opacity-80">{x.z!.from}–{x.z!.to}</span></span>
          );
        })}
      </div>
      <div className="num mt-1 flex justify-between text-[10px] text-muted">
        <span>{FIRST_ROW}열</span><span>{LAST_ROW}열</span>
      </div>
    </div>
  );
}
