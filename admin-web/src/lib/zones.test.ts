import { describe, expect, it } from 'vitest';
import { CABIN_ROWS, FIRST_ROW, LAST_ROW, splitZones, zoneLabel } from './zones';

describe('구역 나누기', () => {
  it('좌석 열은 1–6, 10–48(13 없음)', () => {
    expect(CABIN_ROWS.length).toBe(44);
    expect(CABIN_ROWS.includes(13)).toBe(false);
    expect([FIRST_ROW, LAST_ROW]).toEqual([1, 48]);
  });
  it('3명이면 겹치지 않고 처음부터 끝까지', () => {
    const z = splitZones(3);
    expect(z[0][0]).toBe(1);
    expect(z[2][1]).toBe(48);
    for (let i = 1; i < z.length; i++) expect(z[i][0]).toBeGreaterThan(z[i - 1][1]);
  });
  it('라벨', () => {
    expect(zoneLabel(21, 40)).toBe('21–40열');
    expect(zoneLabel(null, null)).toBe('전체 좌석');
  });
});
