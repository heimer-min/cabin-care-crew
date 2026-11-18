import { useMemo, useState } from 'react';
import { useAircraft, useFlights, useOps } from '../lib/api';
import { errorText } from '../lib/errors';
import { TOTAL_SEATS } from '../lib/shared';
import { todayKst } from '../lib/time';
import type { Aircraft } from '../lib/types';
import { Badge, Button, Card, Dialog, Empty, Field, inputClass, useToast } from '../components/ui';

// UI_SPEC 6.5 기체
// 좌석 QR 인쇄 페이지(승객 웹 qr.html) 주소. 배포 전에는 내 Mac의 승객 웹 서버
const QR_BASE = import.meta.env.VITE_PASSENGER_WEB_URL ?? 'http://localhost:5173';

export function AircraftPage() {
  const aircraft = useAircraft();
  const today = todayKst();
  const flights = useFlights(today, today);
  const [editing, setEditing] = useState<Aircraft | 'new' | null>(null);

  const todayByTail = useMemo(() => {
    const m: Record<string, string[]> = {};
    for (const f of flights.data ?? []) if (f.status !== 'cancelled') (m[f.tail_no] ??= []).push(f.flight_no);
    return m;
  }, [flights.data]);

  return (
    <div className="flex flex-col gap-4">
      <div className="flex justify-end"><Button variant="primary" onClick={() => setEditing('new')}>＋ 기체 추가</Button></div>
      <Card className="overflow-x-auto">
        <table className="w-full min-w-[760px] text-sm">
          <thead>
            <tr className="bg-panel text-left text-xs font-extrabold text-muted">
              {['기체 번호', '기종', '좌석 수', '상태', '오늘 운항편', ''].map((h) => <th key={h} className="px-4 py-2.5">{h}</th>)}
            </tr>
          </thead>
          <tbody>
            {(aircraft.data ?? []).map((a) => (
              <tr key={a.tail_no} className="h-11 border-t border-line hover:bg-panel">
                <td className="num px-4 font-extrabold text-navy">{a.tail_no}</td>
                <td className="px-4">{a.model ?? <span className="text-muted">-</span>}</td>
                <td className="num px-4">{TOTAL_SEATS}</td>
                <td className="px-4">{a.in_service ? <Badge tone="green">운항 가능</Badge> : <Badge tone="orange">정비 중</Badge>}</td>
                <td className="px-4">{todayByTail[a.tail_no]?.join(' → ') ?? <span className="text-muted">없음</span>}</td>
                <td className="px-4 text-right whitespace-nowrap">
                  <a className="mr-2 inline-flex h-9 items-center rounded-[10px] border border-line px-3.5 text-sm font-bold text-navy hover:bg-panel"
                    href={`${QR_BASE}/qr.html?tail=${encodeURIComponent(a.tail_no)}`} target="_blank" rel="noreferrer">좌석 QR</a>
                  <Button onClick={() => setEditing(a)}>수정</Button>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
        {aircraft.isLoading && <Empty>불러오는 중…</Empty>}
      </Card>
      <p className="text-xs text-muted">좌석 수는 시연용 좌석 배치(비즈니스 1–6열, 일반석 10–48열) 기준입니다. 기종별 좌석 배치는 다음 단계에서 나눕니다.</p>
      {editing && <AircraftDialog aircraft={editing === 'new' ? null : editing} onClose={() => setEditing(null)} />}
    </div>
  );
}

function AircraftDialog({ aircraft, onClose }: { aircraft: Aircraft | null; onClose: () => void }) {
  const [v, setV] = useState({ tail_no: aircraft?.tail_no ?? '', model: aircraft?.model ?? '', in_service: aircraft?.in_service ?? true });
  const ops = useOps();
  const toast = useToast();
  const ok = /^[A-Z0-9-]{2,10}$/.test(v.tail_no);

  async function save() {
    try {
      await ops.saveAircraft.mutateAsync({ tail_no: v.tail_no, model: v.model.trim() || null, in_service: v.in_service, isNew: !aircraft });
      toast(aircraft ? '저장했습니다.' : `${v.tail_no} 기체를 추가했습니다.`);
      onClose();
    } catch (e) {
      toast(errorText(e), false);
    }
  }

  return (
    <Dialog open title={aircraft ? `${aircraft.tail_no} 수정` : '기체 추가'} onClose={onClose} width={440}
      footer={<><Button onClick={onClose}>취소</Button><Button variant="primary" disabled={!ok || ops.saveAircraft.isPending} onClick={save}>저장</Button></>}>
      <div className="flex flex-col gap-3">
        <Field label="기체 번호"><input className={inputClass} value={v.tail_no} disabled={!!aircraft} onChange={(e) => setV({ ...v, tail_no: e.target.value.toUpperCase().replace(/[^A-Z0-9-]/g, '') })} placeholder="HL8251" /></Field>
        <Field label="기종"><input className={inputClass} value={v.model} maxLength={30} onChange={(e) => setV({ ...v, model: e.target.value })} placeholder="B787-9" /></Field>
        <Field label="상태">
          <select className={inputClass} value={v.in_service ? '1' : '0'} onChange={(e) => setV({ ...v, in_service: e.target.value === '1' })}>
            <option value="1">운항 가능</option>
            <option value="0">정비 중 (운항편 배정 불가)</option>
          </select>
        </Field>
      </div>
    </Dialog>
  );
}
