import { describe, expect, it } from 'vitest';
import { barLabel, barPos, nowPos } from './gantt';

const w = { start: '2026-11-19', days: 1 };

describe('간트 위치 (한국 시각)', () => {
  it('10:30–12:20 KST', () => {
    const p = barPos(w, '2026-11-19T01:30:00Z', '2026-11-19T03:20:00Z')!;
    expect(p.left).toBeCloseTo((10.5 / 24) * 100);
    expect(p.width).toBeCloseTo((110 / 1440) * 100);
    expect(p.clipL || p.clipR).toBe(false);
  });
  it('자정을 넘으면 잘림, 창 밖이면 없음', () => {
    const p = barPos(w, '2026-11-19T14:00:00Z', '2026-11-19T16:00:00Z')!; // 23:00–01:00 KST
    expect(p.clipR).toBe(true);
    expect(p.left + p.width).toBeCloseTo(100);
    expect(barPos(w, '2026-11-20T01:00:00Z', '2026-11-20T02:00:00Z')).toBeNull();
  });
  it('지금 선', () => {
    expect(nowPos(w, Date.parse('2026-11-19T03:00:00Z'))).toBeCloseTo(50);
    expect(nowPos(w, Date.parse('2026-11-20T03:00:00Z'))).toBeNull();
  });
  it('폭에 따라 글자', () => {
    expect(barLabel(140, 'KE723', '4–24열', true)).toBe('★ KE723 · 4–24열');
    expect(barLabel(60, 'KE723', '4–24열', false)).toBe('KE723');
    expect(barLabel(20, 'KE723', '4–24열', false)).toBe('');
  });
});
