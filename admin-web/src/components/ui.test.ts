import { describe, expect, it } from 'vitest';
import { parseClock } from './ui';

describe('시각 칸 (v4.7)', () => {
  it('숫자만 쳐도 시각으로', () => {
    expect(parseClock('0930')).toBe('09:30');
    expect(parseClock('930')).toBe('09:30');
    expect(parseClock('9:05')).toBe('09:05');
    expect(parseClock('23:59')).toBe('23:59');
  });
  it('틀린 시각은 null', () => {
    expect(parseClock('2460')).toBeNull();
    expect(parseClock('093')).toBeNull();
    expect(parseClock('')).toBeNull();
  });
});
