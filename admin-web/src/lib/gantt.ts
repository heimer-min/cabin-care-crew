import { addDays } from './time';

// 승무원 스케줄 간트 (UI_SPEC 6.8) — 한국 시각 기준 [start 00:00, start+days 00:00)

export const kstMs = (ymd: string) => Date.parse(`${ymd}T00:00:00+09:00`);

export interface Window { start: string; days: number }

/** 막대 위치(%) — 창 밖이면 null, 걸치면 잘라서 */
export function barPos(w: Window, dep: string, arr: string): { left: number; width: number; clipL: boolean; clipR: boolean } | null {
  const s = kstMs(w.start), e = kstMs(addDays(w.start, w.days));
  const a = Date.parse(dep), b = Date.parse(arr);
  if (!(b > s && a < e)) return null;
  const span = e - s;
  const l = Math.max(a, s), r = Math.min(b, e);
  return { left: ((l - s) / span) * 100, width: ((r - l) / span) * 100, clipL: a < s, clipR: b > e };
}

/** 지금 선 위치(%) — 창 밖이면 null */
export function nowPos(w: Window, now = Date.now()): number | null {
  const s = kstMs(w.start), e = kstMs(addDays(w.start, w.days));
  return now >= s && now < e ? ((now - s) / (e - s)) * 100 : null;
}

/** 눈금 시각: 1일 보기는 3시간, 그 밖은 6시간 (자정 제외) */
export const tickHours = (days: number) => (days === 1 ? [3, 6, 9, 12, 15, 18, 21] : [6, 12, 18]);

/** 막대 폭(px)에 따라 보일 글자 */
export function barLabel(px: number, flightNo: string, zone: string, purser: boolean): string {
  const star = purser ? '★ ' : '';
  if (px >= 120) return `${star}${flightNo} · ${zone}`;
  if (px >= 52) return `${star}${flightNo}`;
  return '';
}
