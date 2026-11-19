import { CABIN_ROWS } from './zones';

// 승무원 편성 대화상자의 초안 (UI_SPEC 6.9) — 화면에서 다 고친 뒤 한 번에 저장

export interface DraftRow {
  user_id: string;
  is_purser: boolean;
  /** 입력 칸 그대로 (빈 칸 = 전체 좌석) */
  from: string;
  to: string;
}

export interface SavedRow {
  user_id: string;
  is_purser: boolean;
  zone_from: number | null;
  zone_to: number | null;
}

const num = (v: string) => (v.trim() === '' ? null : Number(v));

/** 초안 줄 → 서버 값. 숫자가 하나만 있거나 범위가 틀리면 null(잘못된 줄) */
export function zoneOf(r: DraftRow): { from: number | null; to: number | null } | null {
  const a = num(r.from), b = num(r.to);
  if (a == null && b == null) return { from: null, to: null };
  if (a == null || b == null || a < 1 || b > 99 || a > b) return null;
  return { from: a, to: b };
}

export const fromSaved = (rows: SavedRow[]): DraftRow[] =>
  rows.map((r) => ({ user_id: r.user_id, is_purser: r.is_purser, from: r.zone_from?.toString() ?? '', to: r.zone_to?.toString() ?? '' }));

export function toSaved(rows: DraftRow[]): SavedRow[] {
  return rows.map((r) => {
    const z = zoneOf(r);
    return { user_id: r.user_id, is_purser: r.is_purser, zone_from: z?.from ?? null, zone_to: z?.to ?? null };
  });
}

/** 줄마다 겹치는 다른 줄: user_id → [{ with, from, to }] */
export function overlaps(rows: DraftRow[]): Record<string, { with: string; from: number; to: number }[]> {
  const out: Record<string, { with: string; from: number; to: number }[]> = {};
  for (const a of rows) {
    const za = zoneOf(a);
    if (!za || za.from == null) continue;
    for (const b of rows) {
      if (a === b) continue;
      const zb = zoneOf(b);
      if (!zb || zb.from == null) continue;
      const from = Math.max(za.from, zb.from), to = Math.min(za.to!, zb.to!);
      if (from <= to) (out[a.user_id] ??= []).push({ with: b.user_id, from, to });
    }
  }
  return out;
}

/** 아무도 맡지 않은 좌석 열을 묶음으로 [[25, 30], …] — 전체 좌석 담당이 있으면 빈 열 없음 */
export function uncovered(rows: DraftRow[]): [number, number][] {
  const zones = rows.map(zoneOf).filter((z): z is { from: number | null; to: number | null } => !!z);
  if (zones.length === 0) return [[CABIN_ROWS[0], CABIN_ROWS[CABIN_ROWS.length - 1]]];
  if (zones.some((z) => z.from == null)) return [];
  const free = CABIN_ROWS.filter((r) => !zones.some((z) => z.from! <= r && r <= z.to!));
  const out: [number, number][] = [];
  for (const r of free) {
    const last = out[out.length - 1];
    const prevIdx = CABIN_ROWS.indexOf(r) - 1;
    if (last && prevIdx >= 0 && CABIN_ROWS[prevIdx] === last[1]) last[1] = r;
    else out.push([r, r]);
  }
  return out;
}

/** 저장된 값과 비교해 바뀐 승무원 수 (추가·빼기·사무장·구역) */
export function changeCount(saved: SavedRow[], draft: DraftRow[]): number {
  const d = toSaved(draft);
  const ids = new Set([...saved.map((r) => r.user_id), ...d.map((r) => r.user_id)]);
  let n = 0;
  for (const id of ids) {
    const a = saved.find((r) => r.user_id === id), b = d.find((r) => r.user_id === id);
    if (!a || !b || a.is_purser !== b.is_purser || a.zone_from !== b.zone_from || a.zone_to !== b.zone_to) n++;
  }
  return n;
}

/** 저장할 수 없는 이유 (없으면 null) */
export function draftProblem(rows: DraftRow[]): string | null {
  if (rows.some((r) => !zoneOf(r))) return '구역 숫자를 확인해 주세요(시작 열 ≤ 끝 열, 1~99).';
  if (Object.keys(overlaps(rows)).length) return '겹치는 구역을 고쳐 주세요.';
  if (rows.filter((r) => r.is_purser).length > 1) return '사무장은 한 명입니다.';
  return null;
}
