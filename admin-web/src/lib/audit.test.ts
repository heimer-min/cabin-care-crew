import { describe, expect, it } from 'vitest';
import { actionLabel, detailText } from './audit';

describe('변경 기록 문구', () => {
  it('상태 변경은 구체적인 이름', () => {
    expect(actionLabel({ action: 'flights.status', detail: { status: ['scheduled', 'cancelled'] } })).toBe('운항편 결항');
    expect(actionLabel({ action: 'flights.status', detail: { status: ['scheduled', 'active'] } })).toBe('비행 시작');
    expect(actionLabel({ action: 'routes.update', detail: null })).toBe('노선 수정');
  });
  it('바뀐 칸만', () => {
    expect(detailText({ action: 'flights.update', detail: { tail_no: ['HL8250', 'HL7788'], price: [280000, 300000] } })).toBe('기체 HL8250 → HL7788 · 가격 280000 → 300000');
    expect(detailText({ action: 'flights.generate', detail: { count: 20 } })).toBe('20편');
  });
});
