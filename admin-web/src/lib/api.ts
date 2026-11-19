import { keepPreviousData, useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { createClient } from '@supabase/supabase-js';
import { supabase } from './supabase';
import config from '../shared/supabase.json';
import { staffEmail, type Staff, type StaffKind } from './staff';
import type { Member, MemberDetail } from './members';
import type { StaffDetail } from './staffDetail';
import type { RequestRow } from './dashboard';
import type { Aircraft, Airport, Assignment, AuditRow, BookingSummary, CatalogStatus, CrewProfile, CrewWarning, Flight, PassengerRow, PendingFlight, Route } from './types';

// 서버 읽기·쓰기. 쓰기는 운영 함수(admin_*) 또는 RLS가 운영 관리자만 허용하는 표 (supabase/migrations/20261119_ops_flights.sql)

async function must<T>(p: PromiseLike<{ data: T | null; error: unknown }>): Promise<T> {
  const { data, error } = await p;
  if (error) throw error;
  return data as T;
}

export const useAirports = () =>
  useQuery({
    queryKey: ['airports'],
    queryFn: async () => {
      const rows = await must<Airport[]>(supabase.from('airports').select('code, tz'));
      return Object.fromEntries(rows.map((a) => [a.code, a.tz])) as Record<string, string>;
    },
    staleTime: Infinity,
  });

export const useAircraft = () =>
  useQuery({
    queryKey: ['aircraft'],
    queryFn: () => must<Aircraft[]>(supabase.from('aircraft').select('tail_no, model, in_service, created_at').order('tail_no', { ascending: true })),
  });

export const useRoutes = () =>
  useQuery({
    queryKey: ['routes'],
    queryFn: () => must<Route[]>(supabase.from('routes').select('*').order('flight_no', { ascending: true }).order('valid_from', { ascending: true })),
  });

export const useFlights = (from: string, to: string) =>
  useQuery({
    queryKey: ['flights', from, to],
    placeholderData: keepPreviousData, // 기간을 바꿀 때 화면이 비지 않게
    queryFn: () =>
      must<Flight[]>(
        supabase.from('flights').select('*').gte('flight_date', from).lte('flight_date', to)
          .order('flight_date', { ascending: true }).order('dep_time', { ascending: true, nullsFirst: false }).limit(1000),
      ),
  });

export const useFlightStats = (from: string, to: string) =>
  useQuery({
    queryKey: ['flight-stats', from, to],
    placeholderData: keepPreviousData,
    queryFn: async () => {
      const rows = await must<{ flight_uid: string; booked: number }[]>(supabase.rpc('admin_flight_stats', { p_from: from, p_to: to }));
      return Object.fromEntries(rows.map((r) => [r.flight_uid, r.booked])) as Record<string, number>;
    },
  });

export const useAudit = () =>
  useQuery({
    queryKey: ['audit'],
    queryFn: () => must<AuditRow[]>(supabase.from('audit_log').select('id, at, actor_label, action, target, detail').order('at', { ascending: false }).limit(200)),
  });

export const useCrew = () =>
  useQuery({
    queryKey: ['crew'],
    queryFn: () => must<CrewProfile[]>(supabase.from('crew_profiles').select('user_id, crew_id, display_name, rank, status, qualified_models').order('crew_id', { ascending: true })),
  });

/** 기간 안 운항편의 배치 (운항편 포함) */
export const useAssignments = (from: string, to: string) =>
  useQuery({
    queryKey: ['assignments', from, to],
    placeholderData: keepPreviousData,
    queryFn: () =>
      must<Assignment[]>(
        supabase.from('crew_assignments').select('id, flight_uid, user_id, is_purser, zone_from, zone_to, flight:flights!inner(*)')
          .gte('flight.flight_date', from).lte('flight.flight_date', to) as unknown as PromiseLike<{ data: Assignment[] | null; error: unknown }>, // 운항편은 하나(多:1)라 객체로 옴
      ),
  });

export const useWarnings = (from: string, to: string) =>
  useQuery({
    queryKey: ['warnings', from, to],
    queryFn: () => must<CrewWarning[]>(supabase.rpc('admin_crew_warnings', { p_from: from, p_to: to })),
  });

/** 편 하나의 판매·매출·취소·처리 대기 (이름 없음) */
export const useBookingSummary = (flightUid: string | null) =>
  useQuery({
    queryKey: ['booking-summary', flightUid],
    enabled: !!flightUid,
    queryFn: async () => (await must<BookingSummary[]>(supabase.rpc('admin_booking_summary', { p_flight_uid: flightUid })))[0],
  });

/** 판매된 좌석 번호 (이름 없음) */
export const useTakenSeats = (flightUid: string | null) =>
  useQuery({
    queryKey: ['taken-seats', flightUid],
    enabled: !!flightUid,
    queryFn: async () => new Set(await must<string[]>(supabase.rpc('taken_seats', { p_flight_uid: flightUid }))),
  });

/** 결항편에 남은 확정 예약 */
export const usePending = () =>
  useQuery({ queryKey: ['pending'], queryFn: () => must<PendingFlight[]>(supabase.rpc('admin_cancelled_pending')) });

/** 탑승객 명단 (v4.5부터 열람 기록 없음, 상세 화면에서 바로 보임) */
export const usePassengerList = (flightUid: string | null) =>
  useQuery({
    queryKey: ['passengers', flightUid],
    enabled: !!flightUid,
    queryFn: () => must<PassengerRow[]>(supabase.rpc('admin_passenger_list', { p_flight_uid: flightUid })),
  });

/** 직원 목록 (승무원 + 운영 관리자, 계정 잠김·최근 로그인 포함) */
/** 매출 (v4.9): 기간의 날짜·좌석 등급별 확정 예약 금액, 누적 합계 */
export const useSales = (from: string, to: string) =>
  useQuery({ queryKey: ['sales', from, to], queryFn: () => must<{ day: string; cabin: 'business' | 'economy'; tickets: number; revenue: number }[]>(supabase.rpc('admin_sales', { p_from: from, p_to: to })) });
export const useSalesTotal = () =>
  useQuery({ queryKey: ['sales-total'], queryFn: async () => (await must<{ tickets: number; revenue: number; business: number; economy: number; cancelled: number }[]>(supabase.rpc('admin_sales_total')))[0] });

/** 회원(승객) 목록·상세 (v4.8) */
export const useMembers = () =>
  useQuery({ queryKey: ['members'], queryFn: () => must<Member[]>(supabase.rpc('admin_member_list')) });
export const useMemberDetail = (userId: string) =>
  useQuery({ queryKey: ['member', userId], queryFn: () => must<MemberDetail>(supabase.rpc('admin_member_detail', { p_user_id: userId })) });

/** 직원 증명사진 보기용 주소 (비공개 보관함 → 1시간짜리 서명 주소, v4.11) */
export const usePhotoUrl = (path: string | null | undefined) =>
  useQuery({
    queryKey: ['photo-url', path],
    enabled: !!path,
    staleTime: 50 * 60 * 1000,
    queryFn: async () => {
      const { data, error } = await supabase.storage.from('crew-photos').createSignedUrl(path!, 3600);
      if (error) throw error;
      return data.signedUrl;
    },
  });

/** 고른 사진을 긴 변 600px JPEG로 줄임 (올리는 용량·시간을 줄이려고) */
async function shrinkPhoto(file: File): Promise<Blob> {
  const bmp = await createImageBitmap(file);
  const k = Math.min(1, 600 / Math.max(bmp.width, bmp.height));
  const c = document.createElement('canvas');
  c.width = Math.round(bmp.width * k);
  c.height = Math.round(bmp.height * k);
  c.getContext('2d')!.drawImage(bmp, 0, 0, c.width, c.height);
  return await new Promise<Blob>((ok, no) => c.toBlob((b) => (b ? ok(b) : no(new Error('BAD_PHOTO'))), 'image/jpeg', 0.88));
}

/** 직원 상세 (v4.9) */
export const useStaffDetail = (userId: string) =>
  useQuery({ queryKey: ['staff-detail', userId], queryFn: () => must<StaffDetail>(supabase.rpc('admin_staff_detail', { p_user_id: userId })) });

export const useStaff = () =>
  useQuery({ queryKey: ['staff'], queryFn: () => must<Staff[]>(supabase.rpc('admin_staff_list')) });

/** 지금 제공하지 않는 항목 (품절·제공 중단) */
export const useCatalogStatus = () =>
  useQuery({ queryKey: ['catalog-status'], queryFn: () => must<CatalogStatus[]>(supabase.from('catalog_status').select('*')) });

/** [from] 이후 접수된 요청 (대시보드 집계용, 이름 없는 칸만) */
export const useRequests = (fromIso: string) =>
  useQuery({
    queryKey: ['requests', fromIso],
    queryFn: () =>
      must<RequestRow[]>(
        supabase.from('requests').select('id, created_at, updated_at, status, flight_uid, seat, category, item, quantity, items, handled_by')
          .gte('created_at', fromIso).order('created_at', { ascending: false }).limit(5000),
      ),
  });

/** 운영 함수 호출 + 관련 목록 새로고침 */
export function useOps() {
  const qc = useQueryClient();
  const refresh = () => Promise.all(['photo-url', 'sales', 'sales-total', 'staff-detail', 'staff', 'members', 'member', 'flights', 'flight-stats', 'passengers', 'taken-seats', 'audit', 'routes', 'aircraft', 'crew', 'assignments', 'warnings', 'booking-summary', 'pending', 'catalog-status'].map((k) => qc.invalidateQueries({ queryKey: [k] })));
  const rpc = <T,>(fn: string, args: Record<string, unknown>) => must<T>(supabase.rpc(fn, args));
  const m = <A, R>(f: (a: A) => Promise<R>) => useMutation<R, Error, A>({ mutationFn: f, onSuccess: refresh });
  const one = async (q: PromiseLike<{ data: unknown[] | null; error: unknown }>) => {
    const rows = await must<unknown[]>(q);
    if (rows.length === 0) throw new Error('ADMIN_ONLY'); // RLS가 막으면 0행
  };
  return {
    /** 품절로 표시(행 추가) 또는 메모 고치기 */
    markUnavailable: m((a: { kind: 'item' | 'meal'; category: string; name: string; note: string | null; exists?: boolean }) =>
      one(
        a.exists // 이미 품절이면 메모만 (DB는 메모 칸만 고칠 수 있게 함)
          ? supabase.from('catalog_status').update({ note: a.note }).eq('kind', a.kind).eq('category', a.category).eq('name', a.name).select()
          : supabase.from('catalog_status').insert({ kind: a.kind, category: a.category, name: a.name, note: a.note }).select(),
      )),
    /** 다시 제공(행 지움) */
    markAvailable: m((a: { kind: 'item' | 'meal'; category: string; name: string }) =>
      one(supabase.from('catalog_status').delete().eq('kind', a.kind).eq('category', a.category).eq('name', a.name).select())),
    addAssignment: m((a: { flightUid: string; userId: string; zoneFrom: number | null; zoneTo: number | null }) =>
      one(supabase.from('crew_assignments').insert({ flight_uid: a.flightUid, user_id: a.userId, zone_from: a.zoneFrom, zone_to: a.zoneTo }).select())),
    setZone: m((a: { id: string; zoneFrom: number | null; zoneTo: number | null }) =>
      one(supabase.from('crew_assignments').update({ zone_from: a.zoneFrom, zone_to: a.zoneTo }).eq('id', a.id).select())),
    removeAssignment: m((id: string) => one(supabase.from('crew_assignments').delete().eq('id', id).select())),
    /** 편성 전체를 한 번에 저장 (UI_SPEC 6.9) — 목록에 없는 배치는 빠짐 */
    saveFlightCrew: m((a: { flightUid: string; crew: { user_id: string; is_purser: boolean; zone_from: number | null; zone_to: number | null }[] }) =>
      rpc<number>('admin_save_flight_crew', { p_flight_uid: a.flightUid, p_crew: a.crew })),
    /** 직원 추가: 별도 연결로 가입 → 운영 관리자 함수가 명단에 넣음 (내 로그인은 그대로) */
    createStaff: m(async (a: { kind: StaffKind; loginId: string; name: string; rank: 'purser' | 'crew'; models: string[]; password: string }) => {
      const temp = createClient(config.url, config.key, { auth: { persistSession: false, autoRefreshToken: false, storageKey: 'cabin-care-staff-signup' } });
      const { data, error } = await temp.auth.signUp({ email: staffEmail(a.kind, a.loginId), password: a.password, options: { data: { name: a.name } } });
      if (error) throw new Error(/already registered|already exists/i.test(error.message) ? 'LOGIN_ID_TAKEN' : /password/i.test(error.message) ? 'WEAK_PASSWORD' : error.message);
      if (!data.user) throw new Error('NOT_STAFF');
      await temp.auth.signOut().catch(() => {});
      await rpc('admin_register_staff', { p_user_id: data.user.id, p_kind: a.kind, p_login_id: a.loginId, p_name: a.name, p_rank: a.rank, p_models: a.models });
    }),
    updateStaff: m((a: { userId: string; name: string; rank?: string | null; status?: string | null; models?: string[] | null }) =>
      rpc('admin_update_staff', { p_user_id: a.userId, p_name: a.name, p_rank: a.rank ?? null, p_status: a.status ?? null, p_models: a.models ?? null })),
    setStaffPassword: m((a: { userId: string; password: string }) => rpc('admin_set_staff_password', { p_user_id: a.userId, p_password: a.password })),
    setStaffLocked: m((a: { userId: string; locked: boolean }) => rpc('admin_set_staff_locked', { p_user_id: a.userId, p_locked: a.locked })),
    deleteStaff: m((userId: string) => rpc('admin_delete_staff', { p_user_id: userId })),
    createMember: m(async (a: { email: string; name: string; password: string }) => {
      // 내 로그인은 그대로 두고 따로 연 연결로 가입 (고객 앱 가입과 같음)
      const temp = createClient(config.url, config.key, { auth: { persistSession: false, autoRefreshToken: false, storageKey: 'cabin-care-member-signup' } });
      const { data, error } = await temp.auth.signUp({ email: a.email.trim(), password: a.password, options: { data: { name: a.name.trim() } } });
      if (error) throw new Error(/already registered|already exists/i.test(error.message) ? 'EMAIL_TAKEN' : /password/i.test(error.message) ? 'WEAK_PASSWORD' : error.message);
      if (!data.user) throw new Error('NOT_MEMBER');
      await temp.auth.signOut().catch(() => {});
      await rpc('admin_note_member_created', { p_user_id: data.user.id });
    }),
    setMemberPassword: m((a: { userId: string; password: string }) => rpc('admin_set_member_password', { p_user_id: a.userId, p_password: a.password })),
    deleteMember: m((userId: string) => rpc('admin_delete_member', { p_user_id: userId })),
    setEmployeeNo: m((a: { userId: string; no: string }) => rpc<string>('admin_set_employee_no', { p_user_id: a.userId, p_no: a.no })),
    /** 사진 올리기: 줄여서 보관함에 올리고 → 경로 지정 → 예전 사진 지움. file이 null이면 지우기만 */
    setStaffPhoto: m(async (a: { userId: string; file: File | null; old: string | null }) => {
      let path: string | null = null;
      if (a.file) {
        if (!/^image\/(jpeg|png|webp)$/.test(a.file.type) || a.file.size > 10 * 1024 * 1024) throw new Error('BAD_PHOTO');
        const blob = await shrinkPhoto(a.file);
        path = `${a.userId}/${Date.now()}.jpg`;
        const up = await supabase.storage.from('crew-photos').upload(path, blob, { contentType: 'image/jpeg', upsert: false });
        if (up.error) throw up.error;
      }
      await rpc('admin_set_staff_photo', { p_user_id: a.userId, p_path: path });
      if (a.old) await supabase.storage.from('crew-photos').remove([a.old]);
    }),
    setPurser: m((a: { flightUid: string; userId: string }) => rpc('admin_set_purser', { p_flight_uid: a.flightUid, p_user_id: a.userId })),
    saveCrew: m((c: Omit<CrewProfile, 'crew_id'>) =>
      one(supabase.from('crew_profiles').update({ display_name: c.display_name, rank: c.rank, status: c.status, qualified_models: c.qualified_models }).eq('user_id', c.user_id).select())),
    startFlight: m((f: Flight) => rpc('start_flight', { p_flight_no: f.flight_no, p_flight_date: f.flight_date, p_tail_no: f.tail_no, p_replace: false })),
    endFlight: m((id: string) => rpc('end_flight', { p_id: id })),
    generate: m((a: { from: string; to: string; flightNos: string[] | null }) =>
      rpc<number>('admin_generate_flights', { p_from: a.from, p_to: a.to, p_flight_nos: a.flightNos })),
    createFlight: m((a: { flightNo: string; date: string; origin: string; destination: string; depLocal: string; durationMin: number; tail: string; price: number; businessPrice: number }) =>
      rpc('admin_create_flight', {
        p_flight_no: a.flightNo, p_date: a.date, p_origin: a.origin, p_destination: a.destination,
        p_dep_local: a.depLocal, p_duration_min: a.durationMin, p_tail: a.tail, p_price: a.price, p_business_price: a.businessPrice,
      })),
    updateFlight: m((a: { id: string; tail: string; depLocal: string; dayOffset: number; durationMin: number; price: number; businessPrice: number }) =>
      rpc('admin_update_flight', {
        p_id: a.id, p_tail: a.tail, p_dep_local: a.depLocal, p_dep_day_offset: a.dayOffset, p_duration_min: a.durationMin, p_price: a.price, p_business_price: a.businessPrice,
      })),
    cancelFlight: m((id: string) => rpc('admin_cancel_flight', { p_id: id })),
    restoreFlight: m((id: string) => rpc('admin_restore_flight', { p_id: id })),
    deleteFlight: m((id: string) => rpc('admin_delete_flight', { p_id: id })),
    saveRoute: m(async (a: { route: Omit<Route, 'updated_at' | 'id'>; id: string | null }) => {
      const q = a.id == null
        ? supabase.from('routes').insert(a.route).select()
        : supabase.from('routes').update(a.route).eq('id', a.id).select();
      const rows = await must<Route[]>(q);
      if (rows.length === 0) throw new Error('ADMIN_ONLY'); // RLS가 막으면 0행
    }),
    deleteRoute: m(async (id: string) => {
      const rows = await must<Route[]>(supabase.from('routes').delete().eq('id', id).select());
      if (rows.length === 0) throw new Error('ADMIN_ONLY');
    }),
    saveAircraft: m(async (a: { tail_no: string; model: string | null; in_service: boolean; isNew: boolean }) => {
      const q = a.isNew
        ? supabase.from('aircraft').insert({ tail_no: a.tail_no, model: a.model, in_service: a.in_service }).select()
        : supabase.from('aircraft').update({ model: a.model, in_service: a.in_service }).eq('tail_no', a.tail_no).select();
      const rows = await must<Aircraft[]>(q);
      if (rows.length === 0) throw new Error('ADMIN_ONLY');
    }),
  };
}
