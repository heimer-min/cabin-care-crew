// 편명 규칙 (UI_SPEC 6.3·6.4, DB public.valid_flight_no와 같음)
// 항공사 코드 2자리 + 숫자 1~4자리 + 접미 문자 0~1개 — KE901, KE9901, KE901D
// 같은 날 같은 편명은 1편만 (운항편 id = 편명-날짜)

export const FLIGHT_NO_RE = /^[A-Z0-9]{2}[0-9]{1,4}[A-Z]?$/;
export const FLIGHT_NO_HINT = '항공사 코드 2자리 + 숫자 1~4자리, 필요하면 끝에 영문 1자 (KE901 · KE9901 · KE901D)';

export const cleanFlightNo = (v: string) => v.toUpperCase().replace(/[^A-Z0-9]/g, '');
export const validFlightNo = (v: string) => FLIGHT_NO_RE.test(v);

const parts = (no: string) => {
  const m = no.match(/^([A-Z0-9]{2})([0-9]{1,4})([A-Z]?)$/);
  return m ? { code: m[1], num: m[2], suffix: m[3] } : null;
};

/** 복편 번호: 가는 편 +1 (KE901 → KE902, KE1209 → KE1210). 4자리를 넘거나 접미 문자가 있으면 null */
export function returnFlightNo(no: string): string | null {
  const p = parts(no);
  if (!p || p.suffix) return null;
  const n = Number(p.num) + 1;
  if (n > 9999) return null;
  return `${p.code}${String(n).padStart(p.num.length, '0')}`;
}

/** 같은 날 같은 편명이 있을 때 쓸 다른 편명: 지연 대체(…D)와 임시편(9 붙이기) */
export function alternativeFlightNos(no: string): { no: string; label: string }[] {
  const p = parts(no);
  if (!p) return [];
  const out: { no: string; label: string }[] = [];
  if (!p.suffix) out.push({ no: `${p.code}${p.num}D`, label: '지연 대체' });
  if (p.num.length <= 3 && !p.suffix) out.push({ no: `${p.code}9${p.num.padStart(3, '0')}`, label: '임시편' });
  return out;
}
