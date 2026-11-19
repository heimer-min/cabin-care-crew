import { useMemo, useState } from 'react';
import { useAircraft, useAirports, useOps, useRoutes } from '../lib/api';
import { errorText } from '../lib/errors';
import { cleanFlightNo, FLIGHT_NO_HINT, returnFlightNo, validFlightNo } from '../lib/flightNo';
import { airportLabel } from '../lib/shared';
import { DAY_NAMES, addDays, arrivalLocal, daysLabel, durationLabel, todayKst, won } from '../lib/time';
import type { Route } from '../lib/types';
import { Badge, Button, Card, Dialog, Empty, Field, inputClass, useConfirm, useToast } from '../components/ui';
import { AirportSelect, DurationInput } from './Flights';

// UI_SPEC 6.4 정기 스케줄 — 구간(공항 쌍)별 묶음, 같은 편명의 기간(시즌)은 여러 줄
const md = (ymd: string) => { const [, m, d] = ymd.split('-').map(Number); return `${m}/${d}`; };
type Draft = Omit<Route, 'id' | 'updated_at'>;
type Editing = { id: string | null; draft: Draft; title: string; lockNo: boolean };

export function SchedulesPage() {
  const routes = useRoutes();
  const tz = useAirports().data ?? {};
  const [editing, setEditing] = useState<Editing | null>(null);
  const [showRules, setShowRules] = useState(true);
  const ops = useOps();
  const toast = useToast();
  const { confirm, confirmNode } = useConfirm();
  const today = todayKst();

  const groups = useMemo(() => {
    const m = new Map<string, Route[]>();
    for (const r of routes.data ?? []) {
      const key = [r.origin, r.destination].sort().join('-');
      m.set(key, [...(m.get(key) ?? []), r]);
    }
    return [...m.entries()].map(([key, list]) => {
      // 그룹의 '가는 편' = 가장 이른 정기편의 출발 공항
      const first = [...list].sort((a, b) => a.flight_no.localeCompare(b.flight_no, 'en', { numeric: true }))[0];
      const out = list.filter((r) => r.origin === first.origin).sort((a, b) => a.dep_local.localeCompare(b.dep_local) || a.flight_no.localeCompare(b.flight_no) || a.valid_from.localeCompare(b.valid_from));
      const back = list.filter((r) => r.origin !== first.origin).sort((a, b) => a.dep_local.localeCompare(b.dep_local) || a.flight_no.localeCompare(b.flight_no) || a.valid_from.localeCompare(b.valid_from));
      // 같은 편명은 기간 순으로 붙여서
      const order = (xs: Route[]) => {
        const nos = [...new Set(xs.map((r) => r.flight_no))];
        return nos.flatMap((no) => xs.filter((r) => r.flight_no === no).sort((a, b) => a.valid_from.localeCompare(b.valid_from)));
      };
      return { key, a: first.origin, b: first.destination, rows: [...order(out), ...order(back)], count: new Set(list.map((r) => r.flight_no)).size };
    }).sort((x, y) => x.a.localeCompare(y.a) || x.b.localeCompare(y.b));
  }, [routes.data]);

  const strip = (r: Route): Draft => {
    const { id: _i, updated_at: _u, ...rest } = r;
    void _i; void _u;
    return rest;
  };
  const arr = (r: Pick<Route, 'valid_from' | 'dep_local' | 'duration_min' | 'origin' | 'destination'>) =>
    arrivalLocal(r.valid_from < today ? today : r.valid_from, r.dep_local, r.duration_min, tz[r.origin] ?? 'Asia/Seoul', tz[r.destination] ?? 'Asia/Seoul');

  async function toggle(r: Route) {
    try {
      await ops.saveRoute.mutateAsync({ id: r.id, route: { ...strip(r), active: !r.active } });
      toast(r.active ? `${r.flight_no} 정기편을 쓰지 않습니다.` : `${r.flight_no} 정기편을 다시 씁니다.`);
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  async function remove(r: Route) {
    if (!(await confirm('정기편 삭제', `${r.flight_no} (${md(r.valid_from)} ~ ${md(r.valid_to)}) 정기편을 삭제할까요?\n이미 만든 운항편은 그대로 남습니다.`, '삭제', true))) return;
    try {
      await ops.deleteRoute.mutateAsync(r.id);
      toast('삭제했습니다.');
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  const addPeriod = (r: Route) => {
    const from = addDays(r.valid_to, 1);
    setEditing({ id: null, lockNo: true, title: `${r.flight_no} 기간 추가`, draft: { ...strip(r), valid_from: from, valid_to: addDays(from, 89) } });
  };
  const addReturn = (r: Route) => {
    const back = arr(r).slice(0, 5);
    const [h, m] = back.split(':').map(Number);
    const t = (h * 60 + m + 60) % 1440;
    setEditing({
      id: null, lockNo: false, title: `${r.flight_no} 복편 추가`,
      draft: { ...strip(r), flight_no: returnFlightNo(r.flight_no) ?? '', origin: r.destination, destination: r.origin, dep_local: `${String(Math.floor(t / 60)).padStart(2, '0')}:${String(t % 60).padStart(2, '0')}:00` },
    });
  };
  const blank: Draft = { flight_no: '', origin: 'ICN', destination: 'NRT', dep_local: '09:00:00', duration_min: 120, days: [1, 2, 3, 4, 5, 6, 7], valid_from: today, valid_to: '2026-12-31', default_tail: null, price: 0, active: true };

  return (
    <div className="flex flex-col gap-4">
      <div className="flex flex-wrap items-start gap-3">
        <Card className="min-w-0 flex-1 border-[#BFD7EE] bg-[#F3F8FD] px-4 py-3">
          <button type="button" className="flex w-full items-center text-left text-sm font-extrabold text-navy" onClick={() => setShowRules((v) => !v)}>
            편명 규칙 <span className="ml-auto text-xs text-muted">{showRules ? '접기 ▴' : '펴기 ▾'}</span>
          </button>
          {showRules && (
            <ul className="mt-2 grid gap-x-6 gap-y-1 text-[13px] text-ink md:grid-cols-2">
              <li>• 같은 날 같은 편명은 <b>1편만</b> 운항합니다.</li>
              <li>• 하루에 여러 번 뜨는 구간은 시간대마다 <b>다른 편명</b>(KE703 · KE705)을 씁니다.</li>
              <li>• 돌아오는 편(복편)은 보통 가는 편 <b>+1</b> (KE901 → KE902).</li>
              <li>• 계절에 따라 시각만 바뀌면 같은 편명에 <b>기간을 추가</b>합니다.</li>
            </ul>
          )}
        </Card>
        <Button variant="primary" onClick={() => setEditing({ id: null, lockNo: false, title: '정기편 추가', draft: blank })}>＋ 정기편 추가</Button>
      </div>
      <p className="-mt-1 text-xs text-muted">정기 스케줄을 바꿔도 이미 만든 운항편은 바뀌지 않습니다. 운항편 화면에서 따로 수정하세요.</p>

      {groups.map((g) => (
        <Card key={g.key} className="overflow-x-auto">
          <div className="flex items-center gap-2 border-b border-line px-4 py-2.5">
            <span className="text-sm font-extrabold text-navy">{airportLabel(g.a)} ⇄ {airportLabel(g.b)}</span>
            <span className="text-xs font-bold text-muted">편명 {g.count}개</span>
          </div>
          <table className="w-full min-w-[1000px] text-sm [&_td]:whitespace-nowrap [&_th]:whitespace-nowrap">
            <thead>
              <tr className="bg-panel text-left text-xs font-extrabold text-muted">
                {['편명', '방향', '출발(현지)', '소요', '도착(현지)', '운항 요일', '기간', '기본 기체', '기본 가격', '사용', ''].map((h) => <th key={h} className="px-4 py-2">{h}</th>)}
              </tr>
            </thead>
            <tbody>
              {g.rows.map((r, i) => {
                const season = i > 0 && g.rows[i - 1].flight_no === r.flight_no;
                const past = r.valid_to < today;
                return (
                  <tr key={r.id} className={`h-11 hover:bg-panel ${season ? 'border-t border-dashed border-line' : 'border-t border-line'} ${r.active && !past ? '' : 'text-muted'}`}>
                    <td className="px-4 font-extrabold text-navy">{season ? <span className="pl-3 text-xs font-bold text-muted">└ 다른 기간</span> : <>{r.flight_no}{r.flight_no.startsWith('ZZ') && <> <Badge tone="gray">점검용</Badge></>}</>}</td>
                    <td className="num px-4">{r.origin} → {r.destination}</td>
                    <td className="num px-4">{r.dep_local.slice(0, 5)}</td>
                    <td className="px-4">{durationLabel(r.duration_min)}</td>
                    <td className="num px-4">{arr(r)}</td>
                    <td className="px-4">{daysLabel(r.days)}</td>
                    <td className="num px-4">{md(r.valid_from)} ~ {md(r.valid_to)}{past && <> <Badge tone="gray">지난 기간</Badge></>}</td>
                    <td className="num px-4">{r.default_tail ?? <Badge tone="orange">없음</Badge>}</td>
                    <td className="num px-4">{won(r.price)}</td>
                    <td className="px-4">
                      <button type="button" role="switch" aria-checked={r.active} aria-label={`${r.flight_no} 사용`} onClick={() => toggle(r)}
                        className={`relative h-6 w-11 rounded-full transition ${r.active ? 'bg-navy' : 'bg-line'}`}>
                        <span className={`absolute top-0.5 h-5 w-5 rounded-full bg-white shadow transition ${r.active ? 'left-[22px]' : 'left-0.5'}`} />
                      </button>
                    </td>
                    <td className="px-4 text-right">
                      <span className="inline-flex items-center gap-1">
                        <Button onClick={() => setEditing({ id: r.id, lockNo: true, title: `${r.flight_no} 정기편 수정`, draft: strip(r) })}>수정</Button>
                        <details className="relative">
                          <summary className="cursor-pointer list-none rounded-lg px-2 py-1 text-lg leading-none text-muted hover:bg-panel" aria-label="메뉴">⋯</summary>
                          <div className="absolute right-0 z-10 mt-1 flex w-32 flex-col rounded-xl border border-line bg-white p-1 text-left text-sm shadow-lg">
                            <MenuItem onClick={() => addPeriod(r)}>기간 추가</MenuItem>
                            {returnFlightNo(r.flight_no) && <MenuItem onClick={() => addReturn(r)}>복편 추가</MenuItem>}
                            <MenuItem danger onClick={() => remove(r)}>삭제</MenuItem>
                          </div>
                        </details>
                      </span>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </Card>
      ))}
      {routes.isLoading && <Card><Empty>불러오는 중…</Empty></Card>}
      {!routes.isLoading && groups.length === 0 && <Card><Empty>정기편이 없습니다. [＋ 정기편 추가]로 만드세요.</Empty></Card>}
      {editing && <RouteDialog editing={editing} onClose={() => setEditing(null)} />}
      {confirmNode}
    </div>
  );
}

function MenuItem({ children, onClick, danger }: { children: string; onClick: () => void; danger?: boolean }) {
  return (
    <button type="button"
      onClick={(e) => { (e.currentTarget.closest('details') as HTMLDetailsElement | null)?.removeAttribute('open'); onClick(); }}
      className={`rounded-lg px-3 py-2 text-left font-bold hover:bg-panel ${danger ? 'text-danger' : 'text-ink'}`}>
      {children}
    </button>
  );
}

function RouteDialog({ editing, onClose }: { editing: Editing; onClose: () => void }) {
  const d = editing.draft;
  const [v, setV] = useState(() => ({
    ...d,
    dep: d.dep_local.slice(0, 5),
    h: Math.floor(d.duration_min / 60),
    m: d.duration_min % 60,
    default_tail: d.default_tail ?? '',
  }));
  const aircraft = useAircraft().data ?? [];
  const tz = useAirports().data ?? {};
  const ops = useOps();
  const toast = useToast();
  const set = (p: Partial<typeof v>) => setV((x) => ({ ...x, ...p }));
  const toggleDay = (n: number) => set({ days: v.days.includes(n) ? v.days.filter((x) => x !== n) : [...v.days, n].sort() });
  const noOk = validFlightNo(v.flight_no);
  const ok = noOk && v.origin !== v.destination && v.days.length > 0 && v.valid_to >= v.valid_from && v.h * 60 + v.m >= 10;

  async function save() {
    try {
      await ops.saveRoute.mutateAsync({
        id: editing.id,
        route: {
          flight_no: v.flight_no, origin: v.origin, destination: v.destination, dep_local: `${v.dep}:00`,
          duration_min: v.h * 60 + v.m, days: v.days, valid_from: v.valid_from, valid_to: v.valid_to,
          default_tail: v.default_tail || null, price: v.price, active: v.active,
        },
      });
      toast(editing.id ? '저장했습니다.' : `${v.flight_no} 정기편을 추가했습니다.`);
      onClose();
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  return (
    <Dialog open title={editing.title} onClose={onClose} width={580}
      footer={<><Button onClick={onClose}>취소</Button><Button variant="primary" disabled={!ok || ops.saveRoute.isPending} onClick={save}>저장</Button></>}>
      <div className="grid grid-cols-2 gap-3">
        <div className="col-span-2">
          <Field label="편명" hint={v.flight_no && !noOk ? `편명 형식이 맞지 않습니다. ${FLIGHT_NO_HINT}` : FLIGHT_NO_HINT}>
            <input className={`${inputClass} w-40`} value={v.flight_no} maxLength={8} disabled={editing.lockNo} onChange={(e) => set({ flight_no: cleanFlightNo(e.target.value) })} placeholder="KE703" />
          </Field>
        </div>
        <AirportSelect label="출발 공항" value={v.origin} onChange={(origin) => set({ origin })} />
        <AirportSelect label="도착 공항" value={v.destination} onChange={(destination) => set({ destination })} />
        <Field label="출발 시각 (현지)" hint={`도착 ${arrivalLocal(v.valid_from, v.dep, v.h * 60 + v.m, tz[v.origin] ?? 'Asia/Seoul', tz[v.destination] ?? 'Asia/Seoul')} (도착 공항 현지)`}>
          <input type="time" className={inputClass} value={v.dep} onChange={(e) => set({ dep: e.target.value })} />
        </Field>
        <DurationInput h={v.h} m={v.m} onChange={(h, m) => set({ h, m })} />
        <div className="col-span-2">
          <Field label="운항 요일">
            <div className="flex flex-wrap gap-1.5">
              {DAY_NAMES.map((n, i) => {
                const on = v.days.includes(i + 1);
                return <button key={n} type="button" onClick={() => toggleDay(i + 1)}
                  className={`h-9 w-10 rounded-lg border text-sm font-bold ${on ? 'border-navy bg-navy text-white' : 'border-line text-muted'}`}>{n}</button>;
              })}
              <Button className="ml-2" onClick={() => set({ days: [1, 2, 3, 4, 5, 6, 7] })}>매일</Button>
            </div>
          </Field>
        </div>
        <Field label="기간 시작"><input type="date" className={inputClass} value={v.valid_from} onChange={(e) => set({ valid_from: e.target.value })} /></Field>
        <Field label="기간 끝"><input type="date" className={inputClass} value={v.valid_to} min={v.valid_from} onChange={(e) => set({ valid_to: e.target.value })} /></Field>
        <Field label="기본 기체">
          <select className={inputClass} value={v.default_tail} onChange={(e) => set({ default_tail: e.target.value })}>
            <option value="">(정하지 않음)</option>
            {aircraft.map((a) => <option key={a.tail_no} value={a.tail_no}>{a.tail_no}{a.model ? ` · ${a.model}` : ''}{a.in_service ? '' : ' (정비 중)'}</option>)}
          </select>
        </Field>
        <Field label="기본 가격 (원)"><input type="number" min={0} step={1000} className={inputClass} value={v.price} onChange={(e) => set({ price: Number(e.target.value) })} /></Field>
      </div>
      <p className="mt-4 text-xs text-muted">같은 편명의 다른 기간과 겹치면 저장되지 않습니다. 이미 만든 운항편은 바뀌지 않습니다.</p>
    </Dialog>
  );
}
