import type { CrewStatus, CrewWarning } from './types';

export const STATUS_LABEL: Record<CrewStatus, string> = { active: '근무', leave: '휴가', sick: '병가' };
export const STATUS_TONE = { active: 'green', leave: 'gray', sick: 'orange' } as const;

/** 경고 한 줄: '⚠️ 김하늘 · KE902-20261119 — 앞 편과의 연결 35분' (UI_SPEC 6.9) */
export function warningText(w: CrewWarning): string {
  const who = w.display_name ? `${w.display_name}` : '';
  const what = w.flight_uid ?? '';
  return [who, what].filter(Boolean).join(' · ') + ` — ${w.detail}`;
}
