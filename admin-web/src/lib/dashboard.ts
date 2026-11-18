import { addDays, localDate } from './time';

// 대시보드 집계 (UI_SPEC 6.11) — 서버의 요청 행을 화면용 숫자로. 화면과 떼어 테스트한다

export interface RequestRow {
  id: string;
  created_at: string;
  updated_at: string;
  status: 'pending' | 'in_progress' | 'done';
  flight_uid: string;
  seat: string;
  category: string;
  item: string;
  quantity: number;
  items: { category: string; item: string; quantity: number }[] | null;
  handled_by: string | null;
}

/** 요청의 품목 줄 (여러 물품이면 items, 아니면 요약 칸) */
export const linesOf = (r: RequestRow) => (r.items?.length ? r.items : [{ category: r.category, item: r.item, quantity: r.quantity }]);

/** '커피 ×2 · 담요' */
export const requestTitle = (r: RequestRow) => linesOf(r).map((l) => `${l.item}${l.quantity > 1 ? ` ×${l.quantity}` : ''}`).join(' · ');

/** 접수→완료 분 (완료가 마지막 변경이므로 updated_at) */
export const handleMinutes = (r: RequestRow) => Math.max(0, Math.round((Date.parse(r.updated_at) - Date.parse(r.created_at)) / 60000));

/** 완료된 요청의 평균 처리 시간(분). 없으면 null */
export function avgMinutes(rows: RequestRow[]): number | null {
  const done = rows.filter((r) => r.status === 'done');
  if (!done.length) return null;
  return Math.round(done.reduce((n, r) => n + handleMinutes(r), 0) / done.length);
}

/** 날짜별(한국 날짜) 요청 수, 빈 날도 0으로 채움 */
export function dailyCounts(rows: RequestRow[], from: string, to: string): { date: string; count: number }[] {
  const m: Record<string, number> = {};
  for (const r of rows) {
    const d = localDate(r.created_at, 'Asia/Seoul');
    m[d] = (m[d] ?? 0) + 1;
  }
  const out: { date: string; count: number }[] = [];
  for (let d = from; d <= to; d = addDays(d, 1)) out.push({ date: d, count: m[d] ?? 0 });
  return out;
}

/** 품목별 수량 합, 많은 순. 상위 [top]개 + 나머지 요약 */
export function topItems(rows: RequestRow[], top = 8): { items: { item: string; count: number }[]; restKinds: number; restCount: number } {
  const m: Record<string, number> = {};
  for (const r of rows) for (const l of linesOf(r)) m[l.item] = (m[l.item] ?? 0) + (l.quantity || 1);
  const all = Object.entries(m).map(([item, count]) => ({ item, count })).sort((a, b) => b.count - a.count || a.item.localeCompare(b.item));
  const rest = all.slice(top);
  return { items: all.slice(0, top), restKinds: rest.length, restCount: rest.reduce((n, x) => n + x.count, 0) };
}

/** 승무원별 완료 건수와 평균 처리 시간, 많은 순 */
export function crewStats(rows: RequestRow[]): { name: string; done: number; avg: number }[] {
  const m: Record<string, number[]> = {};
  for (const r of rows) if (r.status === 'done' && r.handled_by) (m[r.handled_by] ??= []).push(handleMinutes(r));
  return Object.entries(m)
    .map(([name, mins]) => ({ name, done: mins.length, avg: Math.round(mins.reduce((a, b) => a + b, 0) / mins.length) }))
    .sort((a, b) => b.done - a.done || a.name.localeCompare(b.name));
}

/** 접수된 채 [limitMin]분이 넘은 요청 (오래된 것부터) */
export function overdue(rows: RequestRow[], now: number, limitMin = 10): RequestRow[] {
  return rows
    .filter((r) => r.status === 'pending' && now - Date.parse(r.created_at) > limitMin * 60000)
    .sort((a, b) => a.created_at.localeCompare(b.created_at));
}

/** 분 → '6분' / '1시간 5분' */
export const minutesLabel = (m: number | null) => (m == null ? '-' : m < 60 ? `${m}분` : `${Math.floor(m / 60)}시간${m % 60 ? ` ${m % 60}분` : ''}`);

/** 축 위 끝을 보기 좋은 수로 (5 → 5, 7 → 8, 13 → 15, 42 → 50) */
export function niceMax(n: number): number {
  if (n <= 5) return Math.max(1, n);
  const p = 10 ** Math.floor(Math.log10(n));
  for (const s of [1, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10]) if (s * p >= n) return s * p;
  return 10 * p;
}
