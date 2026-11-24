import { supabase } from './supabase';

// UI_SPEC 6.15 AI 사용량 (v4.14) — 젯슨의 AI 서버 두 개가 외부 API를 부른 기록·하루 상한.
// 운영 페이지 로그인 토큰을 그대로 보내고, AI 서버가 이 Supabase에서 관리자(is_admin)인지 확인한다

export const AI_SERVERS = [
  { id: 'demo', label: '시연용 AI', url: 'https://ai-demo.dejavahi.com' },
  { id: 'app', label: '고객 앱용 AI', url: 'https://ai.dejavahi.com' },
] as const;
export type AiServerId = (typeof AI_SERVERS)[number]['id'];

export const API_INFO: Record<string, { label: string; desc: string; free: string }> = {
  google: { label: 'Google 장소 추천', desc: '식당·카페·관광지, ★평점', free: '무료 월 1,000회' },
  google_find: { label: 'Google 장소 찾기', desc: '길찾기 장소 번호', free: '무료 월 5,000회' },
  google_route: { label: 'Google 대중교통 경로', desc: 'Routes API', free: '무료 월 5,000회' },
  kakao: { label: '카카오 로컬', desc: '한국 장소·위치', free: '월 300만 회' },
  weather: { label: '날씨', desc: 'Open-Meteo', free: '상한 없음' },
  geocode: { label: '도시 찾기', desc: 'Open-Meteo 지오코딩', free: '상한 없음' },
  news: { label: '뉴스', desc: 'Google 뉴스 RSS', free: '상한 없음' },
};
export const apiLabel = (id: string) => API_INFO[id]?.label ?? id;

export type UsageApi = {
  id: string; limit: number | null; default_limit: number | null; free_month: number | null;
  today: number; today_errors: number; today_blocked: number; month: number; last: number | null;
};
export type Usage = {
  now: number; day: string; apis: UsageApi[];
  hourly: Record<string, number[]>; dates: string[]; daily: Record<string, number[]>;
  recent: { ts: number; api: string; status: 'ok' | 'error' | 'limit'; ms: number }[];
  changes: { ts: number; who: string; api: string; old: number | null; new: number }[];
};
export type Health = { ok: boolean; model: string; supabase: string | null };

export class AiError extends Error {
  constructor(public kind: 'offline' | 'admin' | 'login' | 'bad', message: string) { super(message); }
}

export const MSG = {
  offline: 'AI 서버에 연결할 수 없습니다. 젯슨이 꺼져 있을 수 있어요.',
  admin: '운영 관리자 계정만 볼 수 있습니다.',
  login: '로그인이 끝났습니다. 다시 로그인해 주세요.',
};

async function call<T>(base: string, path: string, body?: unknown): Promise<T> {
  const { data } = await supabase.auth.getSession(); // 만료가 가까우면 새 토큰으로
  const token = data.session?.access_token ?? '';
  let res: Response;
  try {
    res = await fetch(base + path, {
      method: body === undefined ? 'GET' : 'POST',
      headers: { Authorization: `Bearer ${token}`, ...(body === undefined ? {} : { 'Content-Type': 'application/json' }) },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
  } catch {
    throw new AiError('offline', MSG.offline);
  }
  if (res.status === 403) throw new AiError('admin', MSG.admin);
  if (res.status === 401) throw new AiError('login', MSG.login);
  if (res.status === 400) throw new AiError('bad', '0~10,000 사이 숫자로 넣어 주세요.');
  if (!res.ok) throw new AiError('offline', MSG.offline); // 502(터널은 살아 있고 서버가 꺼짐)·503
  return res.json() as Promise<T>;
}

export const fetchUsage = (base: string) => call<Usage>(base, '/admin/usage');
export const saveLimit = (base: string, api: string, limit: number) => call<{ api: string; old: number; new: number }>(base, '/admin/limits', { api, limit });

export async function fetchHealth(base: string): Promise<Health | null> {
  try {
    const r = await fetch(base + '/health');
    return r.ok ? ((await r.json()) as Health) : null;
  } catch {
    return null;
  }
}

/** 막대 색: 80% 넘으면 주황, 다 차면 빨강 */
export function level(used: number, cap: number | null): 'ok' | 'warn' | 'full' {
  if (!cap) return cap === 0 ? 'full' : 'ok';
  const r = used / cap;
  return r >= 1 ? 'full' : r >= 0.8 ? 'warn' : 'ok';
}

export const pct = (used: number, cap: number | null) => (cap ? Math.min(100, Math.round((used / cap) * 100)) : 0);

/** epoch 초 → '11/23 14:05' (한국 시간), 초까지는 withSec */
export function kst(ts: number | null, withSec = false): string {
  if (ts == null) return '—';
  const f = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Seoul', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', second: '2-digit', hourCycle: 'h23',
  });
  const o: Record<string, string> = {};
  for (const p of f.formatToParts(new Date(ts * 1000))) o[p.type] = p.value;
  return `${Number(o.month)}/${Number(o.day)} ${o.hour}:${o.minute}${withSec ? `:${o.second}` : ''}`;
}

/** 그래프용: '전체'면 API를 더함 */
export function series(rows: Record<string, number[]>, api: string, len: number): number[] {
  if (api !== 'all') return rows[api] ?? Array(len).fill(0);
  const out = Array(len).fill(0);
  for (const v of Object.values(rows)) v.forEach((n, i) => { if (i < len) out[i] += n; });
  return out;
}

export const limitToast = (api: string, old: number | null, nu: number) =>
  `${apiLabel(api)} 하루 상한을 ${(old ?? 0).toLocaleString('ko-KR')}회에서 ${nu.toLocaleString('ko-KR')}회로 바꿨습니다.`;
