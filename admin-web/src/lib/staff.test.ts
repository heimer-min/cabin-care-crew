import { describe, expect, it } from 'vitest';
import { LOGIN_ID_RE, newPassword, nextLoginId, staffEmail } from './staff';

describe('직원 계정', () => {
  it('로그인 이메일', () => {
    expect(staffEmail('crew', 'crew06')).toBe('crew06@crew.cabincare.test');
    expect(staffEmail('admin', 'admin02')).toBe('admin02@ops.cabincare.test');
  });
  it('다음 아이디', () => {
    expect(nextLoginId('crew', ['crew01', 'crew05', 'admin01', 'crewx'])).toBe('crew06');
    expect(nextLoginId('admin', ['crew01'])).toBe('admin01');
    expect(nextLoginId('crew', ['crew09'])).toBe('crew10');
  });
  it('아이디 형식', () => {
    expect(LOGIN_ID_RE.test('crew06')).toBe(true);
    expect(LOGIN_ID_RE.test('Crew06')).toBe(false);
    expect(LOGIN_ID_RE.test('c')).toBe(false);
  });
  it('비밀번호 10자, 헷갈리는 글자 없음', () => {
    const p = newPassword();
    expect(p).toHaveLength(10);
    expect(p).not.toMatch(/[0O1lI]/);
  });
});

import { isUpcoming, staffStats } from './staffDetail';
describe('직원 상세 집계 (v4.9)', () => {
  const now = Date.parse('2026-11-20T03:00:00Z');
  const f = (status: 'scheduled' | 'closed', arr: string, purser = false) => ({
    flight_uid: 'X', flight_no: 'KE1', flight_date: arr.slice(0, 10), tail_no: 'HL1', origin: 'ICN', destination: 'NRT',
    dep_time: new Date(Date.parse(arr) - 7200e3).toISOString(), arr_time: arr, status, is_purser: purser, zone_from: null, zone_to: null, done: 0, flight_requests: 0,
  });
  it('날짜 지난 예정 편은 다가오는 비행이 아님', () => {
    expect(isUpcoming(f('scheduled', '2026-11-18T01:00:00Z'), now)).toBe(false);
    expect(isUpcoming(f('scheduled', '2026-11-21T01:00:00Z'), now)).toBe(true);
  });
  it('처리 시간·사무장·이번 달 비행 시간', () => {
    const r = (c: string, u: string) => ({ id: c, created_at: c, updated_at: u, status: 'done' as const, flight_uid: 'X', seat: '1A', category: 'drink', category_label: '', item: '물', quantity: 1, meal: null, items: null, note: null });
    const s = staffStats({ flights: [f('closed', '2026-11-19T03:00:00Z', true), f('scheduled', '2026-11-21T01:00:00Z')], requests: [r('2026-11-19T01:00:00Z', '2026-11-19T01:04:00Z'), r('2026-11-19T01:00:00Z', '2026-11-19T01:20:00Z')] }, now);
    expect(s).toMatchObject({ done: 2, avgMin: 12, fastPct: 50, flown: 1, upcoming: 1, purser: 1, monthMinutes: 120 });
  });
});
