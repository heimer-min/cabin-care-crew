import cabin from '../shared/cabin.json';

/** 좌석 배치의 열 번호 (13열처럼 없는 열은 빠짐) — 공용 패키지 demoCabin과 같음 */
export const CABIN_ROWS: number[] = cabin.sections.flatMap((s) => {
  const rows: number[] = [];
  for (let r = s.firstRow; r <= s.lastRow; r++) if (!s.skipRows.includes(r)) rows.push(r);
  return rows;
});
export const FIRST_ROW = CABIN_ROWS[0];
export const LAST_ROW = CABIN_ROWS[CABIN_ROWS.length - 1];

/** 승무원 n명이 좌석 열을 앞에서부터 고르게 나눔 → [[시작 열, 끝 열], …] */
export function splitZones(n: number): [number, number][] {
  if (n <= 0) return [];
  const out: [number, number][] = [];
  const size = CABIN_ROWS.length / n;
  for (let i = 0; i < n; i++) {
    const a = CABIN_ROWS[Math.round(i * size)];
    const b = CABIN_ROWS[Math.round((i + 1) * size) - 1];
    out.push([a, b]);
  }
  return out;
}

/** '21–40열' / '전체 좌석' */
export const zoneLabel = (from: number | null, to: number | null) => (from == null || to == null ? '전체 좌석' : `${from}–${to}열`);
