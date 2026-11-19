import { describe, expect, it } from 'vitest';
import { errorText } from './errors';

describe('errorText', () => {
  it('코드 → 문구 (UI_SPEC 6.7)', () => {
    expect(errorText({ message: 'ADMIN_ONLY' })).toBe('운영 관리자만 할 수 있습니다.');
    expect(errorText({ message: 'TAIL_OVERLAP:KE902-20261119' })).toBe('이 기체는 같은 시간에 다른 운항편(KE902-20261119)에 배정되어 있습니다.');
    expect(errorText({ message: 'NO_DEFAULT_TAIL:KE901' })).toContain('KE901 노선에 기본 기체가 없습니다');
    expect(errorText({ message: 'ROUTE_PERIOD_OVERLAP:KE901 11/18~12/31' })).toBe('KE901의 다른 기간(11/18~12/31)과 겹칩니다.');
    expect(errorText({ message: 'new row for relation "flights" violates check constraint "flights_flight_no_check"' })).toContain('항공사 코드 2자리');
    expect(errorText(new Error('something odd'))).toBe('저장하지 못했습니다. 잠시 후 다시 시도해 주세요.');
  });
});
