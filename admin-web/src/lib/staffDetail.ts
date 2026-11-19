import type { FlightStatus } from './types';
import type { Staff } from './staff';
import type { MemberRequest } from './members';

// 직원 상세 (UI_SPEC 6.13-1, v4.9) — 서버 admin_staff_detail 결과와 집계

export interface StaffFlight {
  flight_uid: string;
  flight_no: string;
  flight_date: string;
  tail_no: string;
  origin: string | null;
  destination: string | null;
  dep_time: string | null;
  arr_time: string | null;
  status: FlightStatus;
  is_purser: boolean;
  zone_from: number | null;
  zone_to: number | null;
  done: number; // 이 사람이 이 편에서 완료한 요청
  flight_requests: number; // 이 편의 전체 요청
}

export type StaffRequest = Omit<MemberRequest, 'handled_by' | 'pnr'>;

export interface StaffDetail {
  profile: Staff;
  flights: StaffFlight[];
  requests: StaffRequest[];
  audit: { at: string; action: string; target: string | null }[];
}

/** 아직 탈 편: 예정이고 도착(없으면 출발일 다음 날)이 지나지 않음. 날짜가 지났는데 예정으로 남은 편(비행 시작 안 함)은 지난 기록 */
export const isUpcoming = (f: Pick<StaffFlight, 'status' | 'arr_time' | 'flight_date'>, now = Date.now()) =>
  f.status === 'scheduled' && (f.arr_time ? Date.parse(f.arr_time) : Date.parse(`${f.flight_date}T00:00:00+09:00`) + 86400e3) > now;

/** 접수 → 완료까지 걸린 분 (완료가 아니면 null) */
export const handleMinutes = (r: Pick<StaffRequest, 'status' | 'created_at' | 'updated_at'>) =>
  r.status === 'done' ? Math.max(0, Math.round((Date.parse(r.updated_at) - Date.parse(r.created_at)) / 60000)) : null;

export interface StaffStats {
  done: number;
  avgMin: number | null;
  fastPct: number | null; // 10분 안에 끝낸 비율
  flown: number; // 종료·운항 중 편
  upcoming: number; // 예정 편
  purser: number; // 사무장으로 탄 편 (결항 제외)
  monthMinutes: number; // 이번 달(한국) 탑승 시간 — 종료·운항 중 편
}

export function staffStats(d: Pick<StaffDetail, 'flights' | 'requests'>, now = Date.now()): StaffStats {
  const mins = d.requests.map(handleMinutes).filter((m): m is number => m != null);
  const ym = new Date(now + 9 * 3600e3).toISOString().slice(0, 7);
  const flown = d.flights.filter((f) => f.status === 'closed' || f.status === 'active');
  return {
    done: mins.length,
    avgMin: mins.length ? Math.round(mins.reduce((a, b) => a + b, 0) / mins.length) : null,
    fastPct: mins.length ? Math.round((mins.filter((m) => m <= 10).length / mins.length) * 100) : null,
    flown: flown.length,
    upcoming: d.flights.filter((f) => isUpcoming(f, now)).length,
    purser: d.flights.filter((f) => f.is_purser && f.status !== 'cancelled').length,
    monthMinutes: flown
      .filter((f) => f.flight_date.startsWith(ym) && f.dep_time && f.arr_time)
      .reduce((n, f) => n + Math.round((Date.parse(f.arr_time!) - Date.parse(f.dep_time!)) / 60000), 0),
  };
}

/** 품목별 처리 수 (완료만), 많은 순 */
export function topHandled(requests: StaffRequest[], top = 6): { label: string; value: number }[] {
  const m: Record<string, number> = {};
  for (const r of requests) {
    if (r.status !== 'done') continue;
    const lines = r.items?.length ? r.items : [{ item: r.item, quantity: r.quantity }];
    for (const l of lines) m[l.item] = (m[l.item] ?? 0) + (l.quantity ?? 1);
  }
  return Object.entries(m).map(([label, value]) => ({ label, value })).sort((a, b) => b.value - a.value).slice(0, top);
}
