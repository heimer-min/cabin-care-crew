import { stampKst } from './time';
import type { AuditRow } from './types';

// 변경 기록 문구 (UI_SPEC 6.6)

const ACTION: Record<string, string> = {
  'flights.generate': '정기 스케줄로 운항편 만들기',
  'flights.insert': '운항편 추가',
  'flights.update': '운항편 수정',
  'flights.delete': '운항편 삭제',
  'routes.insert': '정기 스케줄 추가',
  'routes.update': '정기 스케줄 수정',
  'routes.delete': '정기 스케줄 삭제',
  'aircraft.insert': '기체 추가',
  'aircraft.update': '기체 수정',
  'aircraft.delete': '기체 삭제',
  'catalog_status.insert': '품절·제공 중단',
  'catalog_status.update': '품절 메모 수정',
  'catalog_status.delete': '다시 제공',
  'bookings.view': '탑승객 명단 열람',
  'member.create': '회원 추가',
  'member.password': '회원 비밀번호 초기화',
  'member.delete': '회원 삭제',
  'bookings.purge': '취소된 예약 기록 정리 (운항편 삭제)',
  'crew_assignments.save': '승무원 편성 저장',
  'staff.create': '직원 추가',
  'staff.update': '직원 정보 수정',
  'staff.password': '비밀번호 초기화',
  'staff.lock': '계정 잠금',
  'staff.unlock': '잠금 해제',
  'staff.delete': '직원 삭제',
  'crew_assignments.insert': '승무원 배치',
  'crew_assignments.update': '배치 수정',
  'crew_assignments.delete': '배치 빼기',
  'crew_profiles.update': '승무원 정보 수정',
};
const STATUS_LABEL: Record<string, string> = { scheduled: '예정', active: '운항 중', closed: '종료', cancelled: '결항' };
const FIELD: Record<string, string> = {
  tail_no: '기체', dep_time: '출발', arr_time: '도착', price: '가격', status: '상태', model: '기종', in_service: '운항 가능',
  dep_local: '출발(현지)', duration_min: '소요(분)', days: '요일', valid_from: '기간 시작', valid_to: '기간 끝', default_tail: '기본 기체',
  active: '사용', note: '메모', is_purser: '사무장', zone_from: '구역 시작', zone_to: '구역 끝', display_name: '이름', rank: '직급', started_at: '시작 시각', ended_at: '종료 시각', cancelled_at: '결항 시각', sched_dep_time: '원래 출발', employee_no: '사번', photo_path: '사진',
};

/** 'flights.status' 는 바뀐 상태로 구체적인 이름 */
export function actionLabel(r: Pick<AuditRow, 'action' | 'detail'>): string {
  if (r.action === 'flights.status') {
    const to = (r.detail?.status as unknown[] | undefined)?.[1];
    return { active: '비행 시작', closed: '비행 종료', cancelled: '운항편 결항', scheduled: '결항 취소' }[String(to)] ?? '운항편 상태 변경';
  }
  return ACTION[r.action] ?? r.action;
}

const show = (k: string, v: unknown): string => {
  if (v === null || v === undefined) return '없음';
  if (k === 'status') return STATUS_LABEL[String(v)] ?? String(v);
  if (typeof v === 'string' && /^\d{4}-\d{2}-\d{2}T/.test(v)) return stampKst(v).slice(0, -3); // 내용 칸은 분까지
  if (typeof v === 'boolean') return v ? '예' : '아니오';
  if (Array.isArray(v)) return v.join(',');
  return String(v);
};

/** 바뀐 칸만: '기체 HL8250 → HL7788' */
export function detailText(r: Pick<AuditRow, 'action' | 'detail'>): string {
  const d = r.detail ?? {};
  if (r.action === 'flights.generate') return `${d.count ?? 0}편`;
  if (r.action === 'member.create') return String(d.name ?? '');
  if (r.action === 'member.delete') return `예약 ${d.bookings ?? 0}건 함께 삭제`;
  if (r.action === 'bookings.purge') return `취소된 예약 ${d.cancelled_bookings ?? 0}건`;
  if (r.action === 'staff.create') return `${d.kind === 'admin' ? '운영 관리자' : '승무원'} ${String(d.display_name ?? '')}${d.rank === 'purser' ? ' · 사무장' : ''}`;
  if (r.action === 'crew_assignments.save') {
    const after = (d.after as { crew: string; purser: boolean; from: number | null; to: number | null }[] | undefined) ?? [];
    return after.length ? after.map((c) => `${c.crew} ${c.purser ? '★' : ''}${c.from == null ? '전체 좌석' : `${c.from}–${c.to}열`}`).join(', ') : '편성 없음';
  }
  if (r.action.endsWith('.insert') || r.action.endsWith('.delete')) return '';
  return Object.entries(d)
    .filter(([k]) => FIELD[k])
    .map(([k, pair]) => {
      const [a, b] = Array.isArray(pair) ? pair : [undefined, pair];
      return `${FIELD[k]} ${show(k, a)} → ${show(k, b)}`;
    })
    .join(' · ');
}
