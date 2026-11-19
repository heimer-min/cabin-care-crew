// 서버 오류 코드 → 한국어 문구 (UI_SPEC 6.7)
const MESSAGES: Record<string, string> = {
  ADMIN_ONLY: '운영 관리자만 할 수 있습니다.',
  TAIL_UNAVAILABLE: '정비 중인 기체는 배정할 수 없습니다.',
  NOT_SCHEDULED: '예정 상태인 운항편만 바꿀 수 있습니다.',
  NOT_CANCELLED: '결항 상태인 운항편이 아닙니다.',
  HAS_BOOKINGS: '예약이 있는 운항편은 삭제할 수 없습니다. 결항 처리를 사용하세요.',
  BAD_RANGE: '기간을 다시 확인해 주세요(최대 31일).',
  FLIGHT_EXISTS: '같은 날 같은 편명의 운항편이 이미 있습니다. 다른 편명(KE901D · KE9901)을 쓰세요.',
  BAD_FLIGHT_NO: '편명은 항공사 코드 2자리 + 숫자 1~4자리(+ 영문 1자)입니다. 예: KE901',
  ONE_PURSER: '사무장은 한 편에 한 명입니다.',
  BAD_CREW: '편성 내용을 확인해 주세요.',
  LOGIN_ID_TAKEN: '이미 있는 아이디입니다.',
  BAD_LOGIN_ID: '아이디는 영문 소문자·숫자·-·_ 2~20자입니다.',
  WEAK_PASSWORD: '비밀번호는 8자 이상이어야 합니다.',
  NOT_STAFF: '직원 계정이 아닙니다.',
  SELF: '내 계정은 잠그거나 삭제할 수 없습니다.',
  BAD_EMPLOYEE_NO: '사번은 영문 대문자·숫자·- 3~20자입니다. 예: CC-2611-0005',
  EMPLOYEE_NO_TAKEN: '이미 쓰는 사번입니다.',
  BAD_PHOTO: 'JPG·PNG·WEBP 사진(10MB 이하)만 올릴 수 있습니다.',
  NOT_MEMBER: '승객 회원 계정이 아닙니다.',
  EMAIL_TAKEN: '이미 가입된 이메일입니다.',
  LAST_ADMIN: '마지막 운영 관리자는 잠그거나 삭제할 수 없습니다.',
  HAS_HISTORY: '비행 기록이 있는 직원은 삭제할 수 없습니다. 계정 잠금을 쓰세요.',
  BAD_TAIL_NO: '기체 번호를 확인해 주세요.',
  BAD_AIRPORT: '출발·도착 공항을 확인해 주세요.',
  BAD_DURATION: '소요 시간을 확인해 주세요(10분~20시간).',
  BAD_PRICE: '가격을 확인해 주세요.',
  BAD_DATE: '날짜·시각을 확인해 주세요.',
  NO_FLIGHT: '운항편을 찾을 수 없습니다.',
  NO_SCHEDULE: '스케줄 정보가 없는 운항편입니다.',
  CREW_UNAVAILABLE: '휴가·병가 중인 승무원은 배치할 수 없습니다.',
  NOT_ASSIGNABLE: '종료·결항된 운항편에는 배치할 수 없습니다.',
  BAD_ZONE: '구역은 1~99열, 시작 열이 끝 열보다 작거나 같아야 합니다.',
  ALREADY_ASSIGNED: '이미 이 운항편에 배치된 승무원입니다.',
  PURSER_ONLY: '비행 시작·종료는 사무장이 합니다.',
  NO_ASSIGNMENT: '이 운항편에 배치되지 않은 승무원입니다.',
  FLIGHT_CANCELLED: '결항된 운항편은 시작할 수 없습니다.',
};

/** Supabase 오류(또는 아무 오류)를 화면 문구로 */
export function errorText(e: unknown): string {
  const raw = typeof e === 'object' && e && 'message' in e ? String((e as { message: unknown }).message) : String(e);
  const code = raw.trim();
  const overlap = code.match(/^TAIL_OVERLAP:(\S+)/);
  if (overlap) return `이 기체는 같은 시간에 다른 운항편(${overlap[1]})에 배정되어 있습니다.`;
  const crewOverlap = code.match(/^CREW_OVERLAP:(\S+)/);
  if (crewOverlap) return `이 승무원은 같은 시간에 다른 운항편(${crewOverlap[1]})에 배치되어 있습니다.`;
  const zone = code.match(/^ZONE_OVERLAP:(\S+)/);
  if (zone) return `담당 구역이 ${zone[1]} 승무원의 구역과 겹칩니다.`;
  const busy = code.match(/^TAIL_BUSY:(\S+)/);
  if (busy) return `이 기체는 지금 ${busy[1]} 운항 중입니다. 그 비행을 먼저 종료하세요.`;
  const noTail = code.match(/^NO_DEFAULT_TAIL:(\S+)/);
  if (noTail) return `${noTail[1]} 노선에 기본 기체가 없습니다. 노선에서 기본 기체를 정해 주세요.`;
  const assigned = code.match(/^HAS_ASSIGNMENTS:(\d+)(?::(.+))?/);
  if (assigned) return `아직 남은 배치가 ${assigned[1]}편 있습니다${assigned[2] ? ` (${assigned[2]})` : ''}. 승무원 스케줄에서 먼저 빼 주세요.`;
  const period = code.match(/^ROUTE_PERIOD_OVERLAP:(\S+) (\S+)/);
  if (period) return `${period[1]}의 다른 기간(${period[2]})과 겹칩니다.`;
  if (MESSAGES[code]) return MESSAGES[code];
  if (/flights_flight_no_check|routes_flight_no_check/.test(raw)) return MESSAGES.BAD_FLIGHT_NO;
  if (/duplicate key/.test(raw)) return '이미 있는 값입니다.';
  if (/row-level security|permission denied/.test(raw)) return MESSAGES.ADMIN_ONLY;
  return '저장하지 못했습니다. 잠시 후 다시 시도해 주세요.';
}
