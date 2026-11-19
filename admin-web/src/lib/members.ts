// 회원(승객) 관리 (UI_SPEC 6.14, v4.8)

export interface Member {
  user_id: string;
  email: string;
  name: string;
  created_at: string;
  last_sign_in_at: string | null;
  bookings: number;
  upcoming: number;
  cancelled: number;
  requests: number;
  last_booking_at: string | null;
}

export interface MemberBooking {
  id: string;
  pnr: string;
  flight_uid: string;
  flight_no: string;
  flight_date: string;
  origin: string | null;
  destination: string | null;
  dep_time: string | null;
  arr_time: string | null;
  sched_dep_time: string | null;
  flight_status: 'scheduled' | 'active' | 'closed' | 'cancelled';
  seat: string;
  passenger_name: string;
  price: number;
  status: 'confirmed' | 'cancelled';
  created_at: string;
  cancelled_at: string | null;
  rebooked_from: string | null;
  rebook_kind: 'cancel' | 'change' | null;
  rebooked_at: string | null;
  hidden_at: string | null;
}

export interface MemberRequest {
  id: string;
  created_at: string;
  updated_at: string;
  status: 'pending' | 'in_progress' | 'done';
  flight_uid: string;
  seat: string;
  category: string;
  category_label: string;
  item: string;
  quantity: number;
  meal: string | null;
  items: { category_label?: string; item: string; quantity?: number; meal?: string | null }[] | null;
  note: string | null;
  handled_by: string | null;
  pnr: string;
}

export interface MemberDetail {
  member: { user_id: string; email: string; name: string; created_at: string; last_sign_in_at: string | null };
  bookings: MemberBooking[];
  requests: MemberRequest[];
}

export type Tone = 'blue' | 'green' | 'gray' | 'red' | 'orange' | 'gold';

/** 예약 한 건의 지금 상태 (고객 앱 티켓 상태와 같은 말) */
export function bookingState(b: Pick<MemberBooking, 'status' | 'flight_status' | 'arr_time' | 'flight_date'>, now = Date.now()): { label: string; tone: Tone } {
  if (b.status === 'cancelled') return { label: '취소', tone: 'gray' };
  if (b.flight_status === 'cancelled') return { label: '결항 · 처리 대기', tone: 'red' };
  if (b.flight_status === 'active') return { label: '운항 중', tone: 'green' };
  const end = b.arr_time ? Date.parse(b.arr_time) : Date.parse(`${b.flight_date}T00:00:00+09:00`) + 86400e3;
  if (b.flight_status === 'closed' || end < now) return { label: '지난 여행', tone: 'gray' };
  return { label: '예정', tone: 'blue' };
}

export const REQUEST_STATUS: Record<MemberRequest['status'], { label: string; tone: Tone }> = {
  pending: { label: '접수됨', tone: 'orange' },
  in_progress: { label: '준비 중', tone: 'blue' },
  done: { label: '완료', tone: 'green' },
};

/** '커피 ×2 · 담요' */
export function requestText(r: Pick<MemberRequest, 'items' | 'item' | 'quantity'>): string {
  const q = (n?: number) => (n && n > 1 ? ` ×${n}` : '');
  if (r.items && r.items.length) return r.items.map((l) => `${l.item}${q(l.quantity)}`).join(' · ');
  return `${r.item}${q(r.quantity)}`;
}

/** 회원 추가 때 처음 비밀번호 (고객 앱 규칙 6자 이상 — 넉넉히 10자, 헷갈리는 글자 뺌) */
export function memberPassword(): string {
  const chars = 'abcdefghjkmnpqrstuvwxyz23456789';
  const a = new Uint32Array(10);
  crypto.getRandomValues(a);
  return Array.from(a, (x) => chars[x % chars.length]).join('');
}

export const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
