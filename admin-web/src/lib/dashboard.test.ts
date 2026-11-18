import { describe, expect, it } from 'vitest';
import { avgMinutes, niceMax, crewStats, dailyCounts, minutesLabel, overdue, requestTitle, topItems, type RequestRow } from './dashboard';

const r = (p: Partial<RequestRow>): RequestRow => ({
  id: Math.random().toString(36), created_at: '2026-11-19T01:00:00Z', updated_at: '2026-11-19T01:06:00Z', status: 'done',
  flight_uid: 'KE901-20261119', seat: '24A', category: 'drink', item: '커피', quantity: 1, items: null, handled_by: '김하늘', ...p,
});

describe('대시보드 집계', () => {
  it('품목 줄과 제목 (여러 물품이면 items)', () => {
    const multi = r({ items: [{ category: 'drink', item: '커피', quantity: 2 }, { category: 'comfort', item: '담요', quantity: 1 }] });
    expect(requestTitle(multi)).toBe('커피 ×2 · 담요');
    expect(requestTitle(r({ item: '생수', quantity: 3 }))).toBe('생수 ×3');
  });
  it('평균 처리 시간은 완료만', () => {
    expect(avgMinutes([r({}), r({ updated_at: '2026-11-19T01:10:00Z' }), r({ status: 'pending' })])).toBe(8);
    expect(avgMinutes([r({ status: 'pending' })])).toBeNull();
  });
  it('날짜별 수는 한국 날짜, 빈 날은 0', () => {
    const rows = [r({ created_at: '2026-11-18T16:00:00Z' }), r({ created_at: '2026-11-19T01:00:00Z' }), r({ created_at: '2026-11-17T03:00:00Z' })];
    expect(dailyCounts(rows, '2026-11-17', '2026-11-19')).toEqual([
      { date: '2026-11-17', count: 1 }, { date: '2026-11-18', count: 0 }, { date: '2026-11-19', count: 2 },
    ]);
  });
  it('품목 순위는 수량 합, 나머지는 요약', () => {
    const rows = [r({ items: [{ category: 'drink', item: '커피', quantity: 2 }, { category: 'comfort', item: '담요', quantity: 1 }] }), r({ item: '커피' }), r({ item: '생수' })];
    const t = topItems(rows, 2);
    expect(t.items).toEqual([{ item: '커피', count: 3 }, { item: '담요', count: 1 }]);
    expect([t.restKinds, t.restCount]).toEqual([1, 1]);
  });
  it('승무원별 처리', () => {
    const s = crewStats([r({}), r({ handled_by: '이구름' }), r({ handled_by: '이구름', updated_at: '2026-11-19T01:10:00Z' }), r({ status: 'pending' })]);
    expect(s[0]).toEqual({ name: '이구름', done: 2, avg: 8 });
    expect(s[1]).toEqual({ name: '김하늘', done: 1, avg: 6 });
  });
  it('10분 넘게 접수된 요청', () => {
    const now = Date.parse('2026-11-19T01:15:00Z');
    const rows = [r({ status: 'pending', created_at: '2026-11-19T01:00:00Z' }), r({ status: 'pending', created_at: '2026-11-19T01:10:00Z' }), r({ status: 'done' })];
    expect(overdue(rows, now).length).toBe(1);
  });
  it('분 표시', () => {
    expect(minutesLabel(6)).toBe('6분');
    expect(minutesLabel(65)).toBe('1시간 5분');
    expect(minutesLabel(null)).toBe('-');
  });
  it('축 위 끝', () => {
    expect([niceMax(3), niceMax(7), niceMax(13), niceMax(42)]).toEqual([3, 8, 15, 50]);
  });
});
