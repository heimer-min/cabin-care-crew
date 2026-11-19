// 날짜·시각 표시 — DB는 실제 시각(UTC)으로 저장하고, 화면은 공항 현지 시각으로 (DESIGN_V4 6장)

const WEEK = ['일', '월', '화', '수', '목', '금', '토'];
export const DAY_NAMES = ['월', '화', '수', '목', '금', '토', '일']; // 1=월 … 7=일 (DB routes.days)

/** '2026-11-19' → '11/19 (목)' */
export function dateLabel(ymd: string): string {
  const [y, m, d] = ymd.split('-').map(Number);
  const w = new Date(Date.UTC(y, m - 1, d)).getUTCDay();
  return `${m}/${d} (${WEEK[w]})`;
}

function parts(iso: string, tz: string) {
  const f = new Intl.DateTimeFormat('en-CA', {
    timeZone: tz, year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
  });
  const o: Record<string, string> = {};
  for (const p of f.formatToParts(new Date(iso))) o[p.type] = p.value;
  return { date: `${o.year}-${o.month}-${o.day}`, time: `${o.hour}:${o.minute}` };
}

/** 실제 시각 → 그 공항의 현지 'HH:MM' */
export const localTime = (iso: string, tz: string) => parts(iso, tz).time;
/** 실제 시각 → 그 공항의 현지 'YYYY-MM-DD' */
export const localDate = (iso: string, tz: string) => parts(iso, tz).date;

/** 원래 출발보다 몇 분 늦었나 (0이면 정시) */
export function delayMinutes(dep: string | null, sched: string | null): number {
  if (!dep || !sched) return 0;
  return Math.round((new Date(dep).getTime() - new Date(sched).getTime()) / 60000);
}

/** 145 → '2시간 25분' */
export function durationLabel(min: number): string {
  const h = Math.floor(min / 60), m = min % 60;
  if (h === 0) return `${m}분`;
  return m === 0 ? `${h}시간` : `${h}시간 ${m}분`;
}

/** '09:00' + 145분 → '11:25', 날을 넘기면 '01:10 (+1)' */
export function addToClock(hhmm: string, min: number): string {
  const [h, m] = hhmm.split(':').map(Number);
  const total = h * 60 + m + min;
  const day = Math.floor(total / 1440);
  const t = ((total % 1440) + 1440) % 1440;
  const s = `${String(Math.floor(t / 60)).padStart(2, '0')}:${String(t % 60).padStart(2, '0')}`;
  return day > 0 ? `${s} (+${day})` : s;
}

/** [1..7] → '매일' / '월 수 금' */
export function daysLabel(days: number[]): string {
  const s = [...new Set(days)].sort((a, b) => a - b);
  if (s.length === 7) return '매일';
  return s.map((d) => DAY_NAMES[d - 1]).join(' ');
}

/** 오늘 (한국 시각) 'YYYY-MM-DD' */
export const todayKst = () => localDate(new Date().toISOString(), 'Asia/Seoul');

/** 'YYYY-MM-DD' + n일 */
export function addDays(ymd: string, n: number): string {
  const [y, m, d] = ymd.split('-').map(Number);
  return new Date(Date.UTC(y, m - 1, d + n)).toISOString().slice(0, 10);
}

/** 두 날짜 사이 일 수 (끝 - 시작) */
export function daysBetween(from: string, to: string): number {
  return Math.round((Date.parse(to) - Date.parse(from)) / 86400000);
}

/** '2026-11-18T12:05:12Z' → '11/18 21:05:12' (한국 시각) */
export function stampKst(iso: string): string {
  const f = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Seoul', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', second: '2-digit', hourCycle: 'h23',
  });
  const o: Record<string, string> = {};
  for (const p of f.formatToParts(new Date(iso))) o[p.type] = p.value;
  return `${Number(o.month)}/${Number(o.day)} ${o.hour}:${o.minute}:${o.second}`;
}

export const won = (n: number | null | undefined) => (n == null ? '-' : `${n.toLocaleString('ko-KR')}원`);

/** 그 주의 월요일 'YYYY-MM-DD' */
export function mondayOf(ymd: string): string {
  const [y, m, d] = ymd.split('-').map(Number);
  const w = new Date(Date.UTC(y, m - 1, d)).getUTCDay(); // 0=일
  return addDays(ymd, -((w + 6) % 7));
}

/** 두 시각 사이 분 */
export const minutesBetween = (a: string, b: string) => Math.round((Date.parse(b) - Date.parse(a)) / 60000);

/** 운항편 id 'KE901-20261119' → 'KE901 11/19 (목)' */
export function flightLabel(id: string): string {
  const m = id.match(/^(.+)-(\d{4})(\d{2})(\d{2})$/);
  return m ? `${m[1]} ${dateLabel(`${m[2]}-${m[3]}-${m[4]}`)}` : id;
}

/** 운항편 id → 운항 날짜 'YYYY-MM-DD' */
export function flightDateOf(id: string): string | null {
  const m = id.match(/-(\d{4})(\d{2})(\d{2})$/);
  return m ? `${m[1]}-${m[2]}-${m[3]}` : null;
}

/** 시간대의 UTC 차이 '+09:00' (그 날짜 기준) */
function tzOffset(tz: string, ymd: string): string {
  const s = new Intl.DateTimeFormat('en-US', { timeZone: tz, timeZoneName: 'longOffset' }).formatToParts(new Date(`${ymd}T12:00:00Z`))
    .find((p) => p.type === 'timeZoneName')?.value ?? 'GMT';
  return s === 'GMT' ? '+00:00' : s.replace('GMT', '');
}

/** 출발 공항 현지 날짜·시각 + 소요 → 도착 공항 현지 'HH:MM' (다음 날이면 ' (+1)') */
export function arrivalLocal(ymd: string, dep: string, durationMin: number, depTz: string, arrTz: string): string {
  const t = Date.parse(`${ymd}T${dep.slice(0, 5)}:00${tzOffset(depTz, ymd)}`) + durationMin * 60000;
  const iso = new Date(t).toISOString();
  const d = daysBetween(ymd, localDate(iso, arrTz));
  return `${localTime(iso, arrTz)}${d > 0 ? ` (+${d})` : ''}`;
}
