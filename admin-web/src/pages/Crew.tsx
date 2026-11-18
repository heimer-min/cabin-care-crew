import { useMemo, useState } from 'react';
import { useAircraft, useAirports, useAssignments, useCrew, useOps } from '../lib/api';
import { STATUS_LABEL, STATUS_TONE } from '../lib/crew';
import { errorText } from '../lib/errors';
import { addDays, dateLabel, durationLabel, localTime, minutesBetween, todayKst } from '../lib/time';
import type { CrewProfile, CrewRank, CrewStatus } from '../lib/types';
import { Badge, Button, Card, Dialog, Empty, Field, inputClass, useToast } from '../components/ui';

// UI_SPEC 6.8 승무원
const MONTH_LIMIT = 90 * 60;

export function CrewPage() {
  const crew = useCrew();
  const today = todayKst();
  const monthStart = `${today.slice(0, 7)}-01`;
  const month = useAssignments(monthStart, addDays(monthStart, 31));
  const upcoming = useAssignments(today, addDays(today, 14));
  const tz = useAirports().data ?? {};
  const [editing, setEditing] = useState<CrewProfile | null>(null);

  const minutes = useMemo(() => {
    const m: Record<string, number> = {};
    for (const a of month.data ?? []) {
      const f = a.flight;
      if (f.status === 'cancelled' || !f.dep_time || !f.arr_time || f.flight_date.slice(0, 7) !== today.slice(0, 7)) continue;
      m[a.user_id] = (m[a.user_id] ?? 0) + minutesBetween(f.dep_time, f.arr_time);
    }
    return m;
  }, [month.data, today]);

  const next = useMemo(() => {
    const now = new Date().toISOString();
    const m: Record<string, string> = {};
    const list = [...(upcoming.data ?? [])].filter((a) => ['scheduled', 'active'].includes(a.flight.status) && (a.flight.arr_time ?? '') > now)
      .sort((a, b) => (a.flight.dep_time ?? '').localeCompare(b.flight.dep_time ?? ''));
    for (const a of list) {
      if (m[a.user_id]) continue;
      const f = a.flight;
      m[a.user_id] = `${f.flight_no} ${dateLabel(f.flight_date)}${f.dep_time && f.origin ? ` ${localTime(f.dep_time, tz[f.origin] ?? 'Asia/Seoul')}` : ''}`;
    }
    return m;
  }, [upcoming.data, tz]);

  return (
    <div className="flex flex-col gap-4">
      <p className="text-sm text-muted">
        승무원 계정은 프로젝트 폴더에서 <code className="rounded bg-white px-1.5 py-0.5">dart run tool/create_crew_accounts.dart</code>로 만듭니다. 이 화면에서는 이름·직급·상태·자격 기종을 바꿉니다.
      </p>
      <Card className="overflow-x-auto">
        <table className="w-full min-w-[860px] text-sm [&_td]:whitespace-nowrap [&_th]:whitespace-nowrap">
          <thead>
            <tr className="bg-panel text-left text-xs font-extrabold text-muted">
              {['아이디', '이름', '직급', '상태', '자격 기종', '이번 달 비행', '다음 비행', ''].map((h) => <th key={h} className="px-4 py-2.5">{h}</th>)}
            </tr>
          </thead>
          <tbody>
            {(crew.data ?? []).map((c) => {
              const min = minutes[c.user_id] ?? 0;
              return (
                <tr key={c.user_id} className="h-11 border-t border-line hover:bg-panel">
                  <td className="num px-4 text-muted">{c.crew_id}</td>
                  <td className="px-4 font-extrabold text-navy">{c.display_name}</td>
                  <td className="px-4">{c.rank === 'purser' ? <Badge tone="gold">사무장</Badge> : '승무원'}</td>
                  <td className="px-4"><Badge tone={STATUS_TONE[c.status]}>{STATUS_LABEL[c.status]}</Badge></td>
                  <td className="px-4">{c.qualified_models.length ? c.qualified_models.join(', ') : <span className="text-muted">모든 기종</span>}</td>
                  <td className={`num px-4 ${min > MONTH_LIMIT ? 'font-bold text-warn' : ''}`}>{min ? durationLabel(min) : '-'}</td>
                  <td className="num px-4">{next[c.user_id] ?? <span className="text-muted">없음</span>}</td>
                  <td className="px-4 text-right"><Button onClick={() => setEditing(c)}>수정</Button></td>
                </tr>
              );
            })}
          </tbody>
        </table>
        {crew.isLoading && <Empty>불러오는 중…</Empty>}
        {!crew.isLoading && (crew.data ?? []).length === 0 && <Empty>승무원이 없습니다. 위 안내대로 계정을 만든 뒤 명단에 넣어 주세요.</Empty>}
      </Card>
      {editing && <CrewDialog crew={editing} onClose={() => setEditing(null)} />}
    </div>
  );
}

function CrewDialog({ crew: c, onClose }: { crew: CrewProfile; onClose: () => void }) {
  const [v, setV] = useState({ display_name: c.display_name, rank: c.rank, status: c.status, qualified_models: c.qualified_models });
  const models = [...new Set((useAircraft().data ?? []).map((a) => a.model).filter((m): m is string => !!m))].sort();
  const ops = useOps();
  const toast = useToast();
  const ok = v.display_name.trim().length >= 1 && v.display_name.trim().length <= 30;
  const toggle = (m: string) => setV((x) => ({ ...x, qualified_models: x.qualified_models.includes(m) ? x.qualified_models.filter((y) => y !== m) : [...x.qualified_models, m].sort() }));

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
    <Dialog open title={`${c.crew_id} 수정`} onClose={onClose} width={480}
      footer={<><Button onClick={onClose}>취소</Button><Button variant="primary" disabled={!ok || ops.saveCrew.isPending} onClick={save}>저장</Button></>}>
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
        {v.status !== 'active' && <p className="text-xs text-muted">휴가·병가로 바꿔도 이미 한 배치는 남고, 승무원 배치 화면의 경고에 뜹니다.</p>}
      </div>
    </Dialog>
  );
}
