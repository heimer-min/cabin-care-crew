import { describe, expect, it } from 'vitest';
import { direction, pairFlights } from './pairing';
import type { Flight } from './types';

const f = (flight_no: string, origin: string, destination: string, dep: string, arr: string, tail = 'HL8250', date = '2026-11-20', status: Flight['status'] = 'scheduled'): Flight => ({
  id: `${flight_no}-${date.replaceAll('-', '')}`, flight_no, flight_date: date, tail_no: tail, status, origin, destination,
  dep_time: `${date}T${dep}:00+09:00`, arr_time: `${date}T${arr}:00+09:00`, sched_dep_time: null, price: 0, started_at: null, ended_at: null, cancelled_at: null,
});

describe('가는 편·오는 편', () => {
  it('거점(ICN·GMP) 기준 방향', () => {
    expect(direction({ origin: 'ICN', destination: 'NRT' })).toBe('out');
    expect(direction({ origin: 'NRT', destination: 'ICN' })).toBe('in');
    expect(direction({ origin: 'NRT', destination: 'KIX' })).toBeNull();
  });
  it('편명 +1 복편을 가는 편 바로 아래로, 회항 시간', () => {
    const rows = [
      f('KE1201', 'GMP', 'CJU', '08:00', '09:10', 'HL7777'),
      f('KE901', 'ICN', 'NRT', '09:00', '11:25'),
      f('KE1206', 'CJU', 'GMP', '10:30', '11:40', 'HL7777'),
      f('KE902', 'NRT', 'ICN', '13:00', '15:35'),
    ];
    const p = pairFlights(rows);
    expect(p.map((r) => r.flight.flight_no)).toEqual(['KE1201', 'KE1206', 'KE901', 'KE902']);
    expect(p[0].role).toBe('first');
    expect(p[0].turn).toEqual({ minutes: 80, sameTail: true, fromTail: 'HL7777', toTail: 'HL7777' }); // 번호가 +1이 아니어도 같은 기체 회항
    expect(p[2].turn?.minutes).toBe(95);
    expect(p[3].role).toBe('second');
  });
  it('기체가 달라도 편명 +1이면 짝 (기체 다름 표시)', () => {
    const p = pairFlights([f('KE901', 'ICN', 'NRT', '09:00', '11:25'), f('KE902', 'NRT', 'ICN', '13:00', '15:35', 'HL7788')]);
    expect(p[0].turn?.sameTail).toBe(false);
  });
  it('짝이 없으면 그대로, 결항편은 운항편과 짝짓지 않음', () => {
    const p = pairFlights([f('KE723', 'ICN', 'KIX', '10:30', '12:20'), f('KE902', 'NRT', 'ICN', '13:00', '15:35'),
      f('KE724', 'KIX', 'ICN', '14:00', '16:00', 'HL8250', '2026-11-20', 'cancelled')]);
    expect(p.every((r) => r.role === null)).toBe(true);
    expect(p).toHaveLength(3);
  });
});
