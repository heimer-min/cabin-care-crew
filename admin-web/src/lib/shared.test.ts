import { describe, expect, it } from 'vitest';
import { TOTAL_SEATS, airportLabel } from './shared';

describe('공용 JSON', () => {
  it('좌석 수와 공항 이름', () => {
    expect(TOTAL_SEATS).toBe(416); // 비즈니스 6열×6 + 일반석 38열×10
    expect(airportLabel('NRT')).toBe('NRT 도쿄/나리타');
  });
});
