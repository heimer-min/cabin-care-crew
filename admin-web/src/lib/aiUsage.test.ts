import { describe, expect, it } from 'vitest';
import { apiLabel, kst, level, limitToast, pct, series } from './aiUsage';

describe('AI 사용량 (UI_SPEC 6.15)', () => {
  it('막대 색: 80%부터 주황, 다 차면 빨강, 상한 0은 바로 빨강, 상한 없음은 보통', () => {
    expect([level(10, 30), level(24, 30), level(30, 30), level(0, 0), level(5, null)]).toEqual(['ok', 'warn', 'full', 'full', 'ok']);
    expect([pct(240, 1000), pct(1500, 1000), pct(3, null)]).toEqual([24, 100, 0]);
  });
  it('한국 시간 표시', () => {
    expect(kst(Date.UTC(2026, 10, 23, 5, 5, 9) / 1000)).toBe('11/23 14:05');
    expect(kst(Date.UTC(2026, 10, 23, 5, 5, 9) / 1000, true)).toBe('11/23 14:05:09');
    expect(kst(null)).toBe('—');
  });
  it('그래프: 전체는 API를 더함', () => {
    expect(series({ google: [1, 2, 0], kakao: [0, 3, 1] }, 'all', 3)).toEqual([1, 5, 1]);
    expect(series({ google: [1, 2, 0] }, 'news', 3)).toEqual([0, 0, 0]);
  });
  it('저장 알림 문구', () => {
    expect(limitToast('google', 30, 50)).toBe('Google 장소 추천 하루 상한을 30회에서 50회로 바꿨습니다.');
    expect(apiLabel('unknown_x')).toBe('unknown_x');
  });
});
