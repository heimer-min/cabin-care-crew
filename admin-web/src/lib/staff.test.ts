import { describe, expect, it } from 'vitest';
import { LOGIN_ID_RE, newPassword, nextLoginId, staffEmail } from './staff';

describe('직원 계정', () => {
  it('로그인 이메일', () => {
    expect(staffEmail('crew', 'crew06')).toBe('crew06@crew.cabincare.test');
    expect(staffEmail('admin', 'admin02')).toBe('admin02@ops.cabincare.test');
  });
  it('다음 아이디', () => {
    expect(nextLoginId('crew', ['crew01', 'crew05', 'admin01', 'crewx'])).toBe('crew06');
    expect(nextLoginId('admin', ['crew01'])).toBe('admin01');
    expect(nextLoginId('crew', ['crew09'])).toBe('crew10');
  });
  it('아이디 형식', () => {
    expect(LOGIN_ID_RE.test('crew06')).toBe(true);
    expect(LOGIN_ID_RE.test('Crew06')).toBe(false);
    expect(LOGIN_ID_RE.test('c')).toBe(false);
  });
  it('비밀번호 10자, 헷갈리는 글자 없음', () => {
    const p = newPassword();
    expect(p).toHaveLength(10);
    expect(p).not.toMatch(/[0O1lI]/);
  });
});
