import { describe, expect, it } from 'vitest';
import { changeCount, draftProblem, fromSaved, overlaps, toSaved, uncovered, type DraftRow } from './crewDraft';
import { LAST_ROW } from './zones';

const row = (user_id: string, from = '', to = '', is_purser = false): DraftRow => ({ user_id, from, to, is_purser });

describe('편성 초안', () => {
  it('구역 맞바꾸기는 문제없음 (한 번에 저장)', () => {
    const saved = [{ user_id: 'a', is_purser: true, zone_from: 1, zone_to: 20 }, { user_id: 'b', is_purser: false, zone_from: 21, zone_to: LAST_ROW }];
    const d = fromSaved(saved);
    d[0] = { ...d[0], from: '21', to: String(LAST_ROW) };
    d[1] = { ...d[1], from: '1', to: '20' };
    expect(draftProblem(d)).toBeNull();
    expect(changeCount(saved, d)).toBe(2);
    expect(toSaved(d)[1]).toEqual({ user_id: 'b', is_purser: false, zone_from: 1, zone_to: 20 });
  });
  it('겹치면 두 줄 모두 표시하고 저장 불가', () => {
    const d = [row('a', '1', '24'), row('b', '21', '40')];
    const o = overlaps(d);
    expect(o.a).toEqual([{ with: 'b', from: 21, to: 24 }]);
    expect(o.b).toEqual([{ with: 'a', from: 21, to: 24 }]);
    expect(draftProblem(d)).toMatch(/겹치는/);
  });
  it('잘못된 숫자·사무장 둘', () => {
    expect(draftProblem([row('a', '5', '')])).toMatch(/숫자/);
    expect(draftProblem([row('a', '9', '3')])).toMatch(/숫자/);
    expect(draftProblem([row('a', '', '', true), row('b', '', '', true)])).toMatch(/사무장/);
  });
  it('담당 없는 열 (13열은 없음)', () => {
    expect(uncovered([row('a', '1', '12'), row('b', '20', String(LAST_ROW))])).toEqual([[14, 19]]);
    expect(uncovered([row('a', '1', '12'), row('b', '14', String(LAST_ROW))])).toEqual([]);
    expect(uncovered([row('a')])).toEqual([]); // 전체 좌석 담당
    expect(uncovered([])).toEqual([[1, LAST_ROW]]);
  });
  it('추가·빼기도 바뀐 내용', () => {
    const saved = [{ user_id: 'a', is_purser: false, zone_from: null, zone_to: null }];
    expect(changeCount(saved, [row('b')])).toBe(2);
    expect(changeCount(saved, fromSaved(saved))).toBe(0);
  });
});
