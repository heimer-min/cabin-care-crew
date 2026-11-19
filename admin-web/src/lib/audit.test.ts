import { describe, expect, it } from 'vitest';
import { actionLabel, detailText } from './audit';

describe('변경 기록 문구', () => {
  it('상태 변경은 구체적인 이름', () => {
    expect(actionLabel({ action: 'flights.status', detail: { status: ['scheduled', 'cancelled'] } })).toBe('운항편 결항');
    expect(actionLabel({ action: 'flights.status', detail: { status: ['scheduled', 'active'] } })).toBe('비행 시작');
    expect(actionLabel({ action: 'routes.update', detail: null })).toBe('정기 스케줄 수정');
    expect(actionLabel({ action: 'crew_assignments.save', detail: null })).toBe('승무원 편성 저장');
  });
  it('바뀐 칸만', () => {
    expect(detailText({ action: 'flights.update', detail: { tail_no: ['HL8250', 'HL7788'], price: [280000, 300000] } })).toBe('기체 HL8250 → HL7788 · 가격 280000 → 300000');
    expect(detailText({ action: 'flights.generate', detail: { count: 20 } })).toBe('20편');
    expect(detailText({ action: 'crew_assignments.save', detail: { after: [{ crew: 'crew01', purser: true, from: 4, to: 24 }, { crew: 'crew02', purser: false, from: null, to: null }] } }))
      .toBe('crew01 ★4–24열, crew02 전체 좌석');
  });
});
