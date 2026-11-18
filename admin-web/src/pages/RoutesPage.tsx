import { useState } from 'react';
import { useAircraft, useOps, useRoutes } from '../lib/api';
import { errorText } from '../lib/errors';
import { airportLabel } from '../lib/shared';
import { DAY_NAMES, addToClock, daysLabel, durationLabel, todayKst, won } from '../lib/time';
import type { Route } from '../lib/types';
import { Badge, Button, Card, Dialog, Empty, Field, inputClass, useConfirm, useToast } from '../components/ui';
import { AirportSelect, DurationInput } from './Flights';

// UI_SPEC 6.4 노선·정기 스케줄
const md = (ymd: string) => { const [, m, d] = ymd.split('-').map(Number); return `${m}/${d}`; };

export function RoutesPage() {
  const routes = useRoutes();
  const [editing, setEditing] = useState<Route | 'new' | null>(null);
  const ops = useOps();
  const toast = useToast();
  const { confirm, confirmNode } = useConfirm();

  async function toggle(r: Route) {
    try {
      const { updated_at: _u, ...rest } = r;
      void _u;
      await ops.saveRoute.mutateAsync({ route: { ...rest, active: !r.active }, isNew: false });
      toast(r.active ? `${r.flight_no} 노선을 쓰지 않습니다.` : `${r.flight_no} 노선을 다시 씁니다.`);
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  async function remove(r: Route) {
    if (!(await confirm('노선 삭제', `${r.flight_no} 노선을 삭제할까요?\n이미 만든 운항편은 그대로 남습니다.`, '삭제', true))) return;
    try {
      await ops.deleteRoute.mutateAsync(r.flight_no);
      toast('삭제했습니다.');
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  return (
    <div className="flex flex-col gap-4">
      <div className="flex items-center justify-between">
        <p className="text-sm text-muted">노선을 바꿔도 이미 만든 운항편은 바뀌지 않습니다. 운항편 화면에서 따로 수정하세요.</p>
        <Button variant="primary" onClick={() => setEditing('new')}>＋ 노선 추가</Button>
      </div>
      <Card className="overflow-x-auto">
        <table className="w-full min-w-[960px] text-sm [&_td]:whitespace-nowrap [&_th]:whitespace-nowrap">
          <thead>
            <tr className="bg-panel text-left text-xs font-extrabold text-muted">
              {['편명', '구간', '출발(현지)', '소요', '도착(현지)', '운항 요일', '기간', '기본 기체', '기본 가격', '사용', ''].map((h) => <th key={h} className="px-4 py-2.5">{h}</th>)}
            </tr>
          </thead>
          <tbody>
            {(routes.data ?? []).map((r) => (
              <tr key={r.flight_no} className={`h-11 border-t border-line hover:bg-panel ${r.active ? '' : 'text-muted'}`}>
                <td className="px-4 font-extrabold text-navy">{r.flight_no}</td>
                <td className="px-4">{airportLabel(r.origin)} → {airportLabel(r.destination)}</td>
                <td className="num px-4">{r.dep_local.slice(0, 5)}</td>
                <td className="px-4">{durationLabel(r.duration_min)}</td>
                <td className="num px-4">{addToClock(r.dep_local.slice(0, 5), r.duration_min)}</td>
                <td className="px-4">{daysLabel(r.days)}</td>
                <td className="num px-4">{md(r.valid_from)} ~ {md(r.valid_to)}</td>
                <td className="num px-4">{r.default_tail ?? <Badge tone="orange">없음</Badge>}</td>
                <td className="num px-4">{won(r.price)}</td>
                <td className="px-4">
                  <button type="button" role="switch" aria-checked={r.active} onClick={() => toggle(r)}
                    className={`relative h-6 w-11 rounded-full transition ${r.active ? 'bg-navy' : 'bg-line'}`}>
                    <span className={`absolute top-0.5 h-5 w-5 rounded-full bg-white shadow transition ${r.active ? 'left-[22px]' : 'left-0.5'}`} />
                  </button>
                </td>
                <td className="px-4 text-right whitespace-nowrap">
                  <Button onClick={() => setEditing(r)}>수정</Button>{' '}
                  <Button variant="danger" onClick={() => remove(r)}>삭제</Button>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
        {routes.isLoading && <Empty>불러오는 중…</Empty>}
        {!routes.isLoading && (routes.data ?? []).length === 0 && <Empty>노선이 없습니다. [＋ 노선 추가]로 만드세요.</Empty>}
      </Card>
      {editing && <RouteDialog route={editing === 'new' ? null : editing} onClose={() => setEditing(null)} />}
      {confirmNode}
    </div>
  );
}

function RouteDialog({ route, onClose }: { route: Route | null; onClose: () => void }) {
  const today = todayKst();
  const [v, setV] = useState(() => ({
    flight_no: route?.flight_no ?? '',
    origin: route?.origin ?? 'ICN',
    destination: route?.destination ?? 'NRT',
    dep: route?.dep_local.slice(0, 5) ?? '09:00',
    h: Math.floor((route?.duration_min ?? 120) / 60),
    m: (route?.duration_min ?? 120) % 60,
    days: route?.days ?? [1, 2, 3, 4, 5, 6, 7],
    valid_from: route?.valid_from ?? today,
    valid_to: route?.valid_to ?? '2026-12-31',
    default_tail: route?.default_tail ?? '',
    price: route?.price ?? 0,
    active: route?.active ?? true,
  }));
  const aircraft = useAircraft().data ?? [];
  const ops = useOps();
  const toast = useToast();
  const set = (p: Partial<typeof v>) => setV((x) => ({ ...x, ...p }));
  const toggleDay = (d: number) => set({ days: v.days.includes(d) ? v.days.filter((x) => x !== d) : [...v.days, d].sort() });
  const flightNoOk = /^[A-Z0-9]{2,10}$/.test(v.flight_no);
  const ok = flightNoOk && v.origin !== v.destination && v.days.length > 0 && v.valid_to >= v.valid_from && v.h * 60 + v.m >= 10;

  async function save() {
    try {
      await ops.saveRoute.mutateAsync({
        isNew: !route,
        route: {
          flight_no: v.flight_no, origin: v.origin, destination: v.destination, dep_local: `${v.dep}:00`,
          duration_min: v.h * 60 + v.m, days: v.days, valid_from: v.valid_from, valid_to: v.valid_to,
          default_tail: v.default_tail || null, price: v.price, active: v.active,
        },
      });
      toast(route ? '저장했습니다.' : `${v.flight_no} 노선을 추가했습니다.`);
      onClose();
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  return (
    <Dialog open title={route ? `${route.flight_no} 노선 수정` : '노선 추가'} onClose={onClose} width={560}
      footer={<><Button onClick={onClose}>취소</Button><Button variant="primary" disabled={!ok || ops.saveRoute.isPending} onClick={save}>저장</Button></>}>
      <div className="grid grid-cols-2 gap-3">
        <Field label="편명" hint={!route && v.flight_no && !flightNoOk ? '영문 대문자·숫자 2~10자' : undefined}>
          <input className={inputClass} value={v.flight_no} disabled={!!route} onChange={(e) => set({ flight_no: e.target.value.toUpperCase().replace(/[^A-Z0-9]/g, '') })} placeholder="KE703" />
        </Field>
        <Field label="기본 가격 (원)"><input type="number" min={0} step={1000} className={inputClass} value={v.price} onChange={(e) => set({ price: Number(e.target.value) })} /></Field>
        <AirportSelect label="출발 공항" value={v.origin} onChange={(origin) => set({ origin })} />
        <AirportSelect label="도착 공항" value={v.destination} onChange={(destination) => set({ destination })} />
        <Field label="출발 시각 (현지)" hint={`도착 ${addToClock(v.dep, v.h * 60 + v.m)} (현지)`}>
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
      </div>
      {route && <p className="mt-4 text-xs text-muted">이미 만든 운항편은 바뀌지 않습니다. 운항편 화면에서 따로 수정하세요.</p>}
    </Dialog>
  );
}
