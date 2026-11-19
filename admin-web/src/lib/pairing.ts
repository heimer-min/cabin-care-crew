import { returnFlightNo } from './flightNo';
import type { Flight } from './types';

// 운항편 가는 편·오는 편 (UI_SPEC 6.3, v4.6)

/** 거점 공항: 여기서 떠나면 가는 편, 여기로 돌아오면 오는 편 */
export const HUBS = ['ICN', 'GMP'];

export function direction(f: Pick<Flight, 'origin' | 'destination'>): 'out' | 'in' | null {
  if (f.origin && HUBS.includes(f.origin)) return 'out';
  if (f.destination && HUBS.includes(f.destination)) return 'in';
  return null;
}

export interface Turn {
  /** 가는 편 도착 → 복편 출발 (분) */
  minutes: number;
  sameTail: boolean;
  fromTail: string;
  toTail: string;
}

export interface PairedRow {
  flight: Flight;
  /** 왕복 묶음에서 위치: 가는 편 'first', 복편 'second', 짝 없음 null */
  role: 'first' | 'second' | null;
  /** first 줄에만: 회항 정보 */
  turn?: Turn;
}

const reverseOf = (f: Flight, g: Flight) => g.origin === f.destination && g.destination === f.origin;
const after = (f: Flight, g: Flight) => !!f.arr_time && !!g.dep_time && g.dep_time >= f.arr_time;

/** 가는 편 바로 아래에 복편을 붙인다. 짝: ① 편명 +1·공항 반대 ② 같은 기체가 반대로 이어서 뜨는 편. 나머지는 원래 순서 */
export function pairFlights(rows: Flight[]): PairedRow[] {
  const used = new Set<string>();
  const partner = new Map<string, Flight>();
  for (const f of rows) {
    if (used.has(f.id) || direction(f) !== 'out' || !f.arr_time) continue;
    const cands = rows.filter((g) => g.id !== f.id && !used.has(g.id) && reverseOf(f, g) && after(f, g) && g.status !== 'cancelled' === (f.status !== 'cancelled'));
    const byNo = returnFlightNo(f.flight_no);
    const earliest = (xs: Flight[]) => [...xs].sort((a, b) => (a.dep_time ?? '').localeCompare(b.dep_time ?? ''))[0];
    const g = earliest(cands.filter((x) => x.flight_no === byNo && x.flight_date === f.flight_date))
      ?? earliest(cands.filter((x) => x.tail_no === f.tail_no && x.flight_date === f.flight_date));
    if (g) {
      used.add(f.id);
      used.add(g.id);
      partner.set(f.id, g);
    }
  }
  const out: PairedRow[] = [];
  const placed = new Set<string>();
  for (const f of rows) {
    if (placed.has(f.id)) continue;
    const g = partner.get(f.id);
    if (g) {
      out.push({
        flight: f, role: 'first',
        turn: { minutes: Math.round((Date.parse(g.dep_time!) - Date.parse(f.arr_time!)) / 60000), sameTail: f.tail_no === g.tail_no, fromTail: f.tail_no, toTail: g.tail_no },
      });
      out.push({ flight: g, role: 'second' });
      placed.add(f.id);
      placed.add(g.id);
    } else if (!used.has(f.id)) {
      out.push({ flight: f, role: null });
      placed.add(f.id);
    }
  }
  return out;
}
