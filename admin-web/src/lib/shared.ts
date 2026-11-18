// 공용 패키지(cabin_core)에서 내보낸 값 — tool/export_shared.dart 로 만든 JSON만 읽는다
import cabin from '../shared/cabin.json';
import airports from '../shared/airports.json';

export const TOTAL_SEATS: number = cabin.totalSeats;
export const AIRPORTS: { code: string; ko: string; en: string }[] = airports;

/** 'ICN' → 'ICN 인천' */
export function airportLabel(code: string | null | undefined): string {
  if (!code) return '-';
  const a = AIRPORTS.find((x) => x.code === code);
  return a ? `${code} ${a.ko}` : code;
}
