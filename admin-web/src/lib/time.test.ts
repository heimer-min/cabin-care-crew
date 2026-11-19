import { describe, expect, it } from 'vitest';
import { addDays, addToClock, dateLabel, daysBetween, daysLabel, delayMinutes, durationLabel, localDate, localTime } from './time';

describe('time', () => {
  it('날짜 라벨에 요일', () => expect(dateLabel('2026-11-19')).toBe('11/19 (목)'));
  it('공항 현지 시각', () => {
    expect(localTime('2026-11-19T04:00:00Z', 'Asia/Tokyo')).toBe('13:00');
    expect(localTime('2026-11-18T22:00:00Z', 'Asia/Seoul')).toBe('07:00');
    expect(localDate('2026-11-18T22:00:00Z', 'Asia/Seoul')).toBe('2026-11-19');
  });
  it('지연 분', () => {
    expect(delayMinutes('2026-11-19T00:30:00Z', '2026-11-19T00:00:00Z')).toBe(30);
    expect(delayMinutes(null, '2026-11-19T00:00:00Z')).toBe(0);
  });
  it('소요 시간·도착 시각', () => {
    expect(durationLabel(145)).toBe('2시간 25분');
    expect(durationLabel(60)).toBe('1시간');
    expect(addToClock('09:00', 145)).toBe('11:25');
    expect(addToClock('23:30', 110)).toBe('01:20 (+1)');
  });
  it('운항 요일', () => {
    expect(daysLabel([1, 2, 3, 4, 5, 6, 7])).toBe('매일');
    expect(daysLabel([5, 1, 3])).toBe('월 수 금');
  });
  it('날짜 더하기·차이', () => {
    expect(addDays('2026-11-30', 1)).toBe('2026-12-01');
    expect(daysBetween('2026-11-18', '2026-12-18')).toBe(30);
  });
});

describe('운항편 id', () => {
  it('이름·날짜', async () => {
    const { flightLabel, flightDateOf } = await import('./time');
    expect(flightLabel('KE901-20261119')).toBe('KE901 11/19 (목)');
    expect(flightDateOf('KE901D-20261120')).toBe('2026-11-20');
  });
});

describe('도착 현지 시각', () => {
  it('시간대가 다르면 반영', async () => {
    const { arrivalLocal } = await import('./time');
    expect(arrivalLocal('2026-11-19', '09:00', 145, 'Asia/Seoul', 'Asia/Tokyo')).toBe('11:25');
    expect(arrivalLocal('2026-11-19', '23:00', 120, 'Asia/Seoul', 'Asia/Seoul')).toBe('01:00 (+1)');
    expect(arrivalLocal('2026-11-19', '10:00', 600, 'Asia/Seoul', 'America/Los_Angeles')).toBe('03:00');
  });
});
