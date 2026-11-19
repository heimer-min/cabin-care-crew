import { describe, expect, it } from 'vitest';
import { alternativeFlightNos, cleanFlightNo, returnFlightNo, validFlightNo } from './flightNo';

describe('편명 규칙', () => {
  it('항공사 코드 2자리 + 숫자 1~4자리 + 접미 0~1자', () => {
    for (const ok of ['KE901', 'KE9901', 'KE901D', 'ZZ801', '7C1101', 'KE1']) expect(validFlightNo(ok), ok).toBe(true);
    for (const bad of ['K1', 'KEABC', 'KE12345', 'KE901DD', 'KE', 'KE-901']) expect(validFlightNo(bad), bad).toBe(false);
  });
  it('입력 정리', () => expect(cleanFlightNo('ke 901-d')).toBe('KE901D'));
  it('복편은 +1', () => {
    expect(returnFlightNo('KE901')).toBe('KE902');
    expect(returnFlightNo('KE1209')).toBe('KE1210');
    expect(returnFlightNo('KE009')).toBe('KE010');
    expect(returnFlightNo('KE9999')).toBeNull();
    expect(returnFlightNo('KE901D')).toBeNull();
  });
  it('같은 날 겹칠 때 제안', () => {
    expect(alternativeFlightNos('KE901').map((a) => a.no)).toEqual(['KE901D', 'KE9901']);
    expect(alternativeFlightNos('KE1201').map((a) => a.no)).toEqual(['KE1201D']);
    expect(alternativeFlightNos('KE901D')).toEqual([]);
  });
});
