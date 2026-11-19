// 직원 목록 (UI_SPEC 6.13) — DB public.staff_email 과 같은 규칙

export type StaffKind = 'crew' | 'admin';

export interface Staff {
  user_id: string;
  kind: StaffKind;
  login_id: string;
  display_name: string;
  rank: 'purser' | 'crew' | null;
  status: 'active' | 'leave' | 'sick' | null;
  qualified_models: string[];
  locked: boolean;
  last_sign_in_at: string | null;
  created_at: string;
}

export const KIND_LABEL: Record<StaffKind, string> = { crew: '승무원', admin: '운영 관리자' };
export const LOGIN_ID_RE = /^[a-z0-9_-]{2,20}$/;

export const staffEmail = (kind: StaffKind, loginId: string) => `${loginId}@${kind === 'crew' ? 'crew' : 'ops'}.cabincare.test`;

/** 다음 아이디 제안: crew01~crew05 → crew06, 없으면 crew01 */
export function nextLoginId(kind: StaffKind, taken: string[]): string {
  const prefix = kind === 'crew' ? 'crew' : 'admin';
  const nums = taken.map((t) => t.match(new RegExp(`^${prefix}(\\d+)$`))?.[1]).filter((n): n is string => !!n).map(Number);
  const n = (nums.length ? Math.max(...nums) : 0) + 1;
  return `${prefix}${String(n).padStart(2, '0')}`;
}

/** 처음·초기화 비밀번호 10자 (헷갈리는 글자 0·O·1·l·I 빼고) */
export function newPassword(len = 10, rand: (n: number) => number = cryptoRand): string {
  const chars = 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  return Array.from({ length: len }, () => chars[rand(chars.length)]).join('');
}

function cryptoRand(n: number): number {
  const a = new Uint32Array(1);
  crypto.getRandomValues(a);
  return a[0] % n;
}
