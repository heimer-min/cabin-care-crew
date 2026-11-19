-- v4.8 회원 관리 · 결항 티켓 숨기기 막기 · 결항 시 승무원 배치 해제 · 승무원 앱 편성 명단
-- 20261121_delete_flight.sql 다음에 실행. 여러 번 실행해도 됨.

-- 1) 티켓 숨기기: 결항됐는데 아직 변경·취소하지 않은 티켓은 숨길 수 없게 -------------------
--    (승객이 처리하지 않은 결항 티켓을 지워 버리면 변경·환불 안내를 못 봄)
create or replace function public.hide_ticket(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare b public.bookings; f public.flights;
begin
  if auth.uid() is null then raise exception 'LOGIN_REQUIRED' using errcode = 'P0001'; end if;
  select * into b from public.bookings where id = p_id and user_id = auth.uid();
  if not found then raise exception 'CANNOT_HIDE' using errcode = 'P0001'; end if;
  select * into f from public.flights where id = b.flight_uid;
  -- 숨길 수 있는 것: 취소한 예약, 또는 (결항이 아닌) 종료·지난 여행
  if not (b.status = 'cancelled'
          or (f.status <> 'cancelled'
              and (f.status = 'closed'
                   or coalesce(f.arr_time, (f.flight_date + 1)::timestamp at time zone 'Asia/Seoul') < now()))) then
    raise exception 'CANNOT_HIDE' using errcode = 'P0001';
  end if;
  update public.bookings set hidden_at = now() where id = b.id and hidden_at is null;
end $$;
revoke execute on function public.hide_ticket(uuid) from public, anon;
grant execute on function public.hide_ticket(uuid) to authenticated;

-- 이미 숨겨진 '처리 안 한 결항 티켓'은 다시 보이게
update public.bookings b set hidden_at = null
  from public.flights f
 where f.id = b.flight_uid and f.status = 'cancelled' and b.status = 'confirmed' and b.hidden_at is not null;

-- 2) 결항 처리하면 그 편의 승무원 배치를 모두 해제 ------------------------------------------
--    배치 행 삭제는 변경 기록 트리거가 한 줄씩 남김. 결항 취소(되돌리기)는 배치를 되살리지 않음 → 다시 편성
create or replace function public.admin_cancel_flight(p_id text)
returns public.flights language plpgsql security definer set search_path = public as $$
declare v_row public.flights;
begin
  perform public.ops_require_admin();
  update public.flights set status = 'cancelled', cancelled_at = now()
   where id = p_id and status = 'scheduled'
  returning * into v_row;
  if not found then raise exception 'NOT_SCHEDULED' using errcode = 'P0001'; end if;
  delete from public.crew_assignments where flight_uid = p_id;
  return v_row;
end $$;
revoke execute on function public.admin_cancel_flight(text) from public, anon;
grant execute on function public.admin_cancel_flight(text) to authenticated;

-- 이미 결항된 편에 남은 배치 정리
delete from public.crew_assignments a using public.flights f where f.id = a.flight_uid and f.status = 'cancelled';

-- 3) 승무원 앱: 이 편에 배치된 승무원 전부 (로그인 여부와 상관없이, 배치 현황 화면) ------------
create or replace function public.flight_crew_roster(p_flight_uid text)
returns table (user_id uuid, crew_id text, display_name text, is_purser boolean, zone_from int, zone_to int)
language plpgsql stable security definer set search_path = public as $$
begin
  if not (exists (select 1 from public.crew_profiles where crew_profiles.user_id = auth.uid()) or public.is_admin()) then
    raise exception 'CREW_ONLY' using errcode = 'P0001';
  end if;
  return query
    select a.user_id, p.crew_id, p.display_name, a.is_purser, a.zone_from, a.zone_to
      from public.crew_assignments a join public.crew_profiles p on p.user_id = a.user_id
     where a.flight_uid = p_flight_uid
     order by a.is_purser desc, a.zone_from nulls first, p.crew_id;
end $$;
revoke execute on function public.flight_crew_roster(text) from public, anon;
grant execute on function public.flight_crew_roster(text) to authenticated;

-- 4) 회원(승객) 관리 — 운영 관리자만 ------------------------------------------------------
-- 회원 = 로그인 계정 중 승무원·운영 관리자 명단에 없는 것
create or replace function public.member_check(p_user_id uuid)
returns void language plpgsql stable security definer set search_path = public as $$
begin
  if not exists (select 1 from auth.users where id = p_user_id)
     or exists (select 1 from public.crew_profiles where user_id = p_user_id)
     or exists (select 1 from public.admin_profiles where user_id = p_user_id) then
    raise exception 'NOT_MEMBER' using errcode = 'P0001';
  end if;
end $$;
revoke all on function public.member_check(uuid) from public, anon, authenticated;

create or replace function public.admin_member_list()
returns table (user_id uuid, email text, name text, created_at timestamptz, last_sign_in_at timestamptz,
               bookings int, upcoming int, cancelled int, requests int, last_booking_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  return query
    select u.id, u.email::text, coalesce(u.raw_user_meta_data->>'name', '')::text, u.created_at, u.last_sign_in_at,
           (select count(*)::int from public.bookings b where b.user_id = u.id),
           (select count(*)::int from public.bookings b join public.flights f on f.id = b.flight_uid
             where b.user_id = u.id and b.status = 'confirmed' and f.status in ('scheduled', 'active')),
           (select count(*)::int from public.bookings b where b.user_id = u.id and b.status = 'cancelled'),
           (select count(*)::int from public.requests r join public.bookings b on b.id = r.booking_id where b.user_id = u.id),
           (select max(b.created_at) from public.bookings b where b.user_id = u.id)
      from auth.users u
     where not exists (select 1 from public.crew_profiles c where c.user_id = u.id)
       and not exists (select 1 from public.admin_profiles a where a.user_id = u.id)
     order by u.created_at desc;
end $$;

-- 한 회원의 모든 예약·요청 (숨긴 티켓 포함)
create or replace function public.admin_member_detail(p_user_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v jsonb;
begin
  perform public.ops_require_admin();
  perform public.member_check(p_user_id);
  select jsonb_build_object(
    'member', (select jsonb_build_object('user_id', u.id, 'email', u.email, 'name', coalesce(u.raw_user_meta_data->>'name', ''),
                                         'created_at', u.created_at, 'last_sign_in_at', u.last_sign_in_at)
                 from auth.users u where u.id = p_user_id),
    'bookings', coalesce((select jsonb_agg(jsonb_build_object(
        'id', b.id, 'pnr', b.pnr, 'flight_uid', b.flight_uid, 'flight_no', f.flight_no, 'flight_date', f.flight_date,
        'origin', f.origin, 'destination', f.destination, 'dep_time', f.dep_time, 'arr_time', f.arr_time,
        'sched_dep_time', f.sched_dep_time, 'flight_status', f.status, 'seat', b.seat, 'passenger_name', b.passenger_name,
        'price', b.price, 'status', b.status, 'created_at', b.created_at, 'cancelled_at', b.cancelled_at,
        'rebooked_from', b.rebooked_from, 'rebook_kind', b.rebook_kind, 'rebooked_at', b.rebooked_at, 'hidden_at', b.hidden_at)
        order by b.created_at desc)
      from public.bookings b join public.flights f on f.id = b.flight_uid where b.user_id = p_user_id), '[]'::jsonb),
    'requests', coalesce((select jsonb_agg(jsonb_build_object(
        'id', r.id, 'created_at', r.created_at, 'updated_at', r.updated_at, 'status', r.status, 'flight_uid', r.flight_uid,
        'seat', r.seat, 'category', r.category, 'category_label', r.category_label, 'item', r.item, 'quantity', r.quantity,
        'meal', r.meal, 'items', r.items, 'note', r.note, 'handled_by', r.handled_by, 'pnr', b.pnr)
        order by r.created_at desc)
      from public.requests r join public.bookings b on b.id = r.booking_id where b.user_id = p_user_id), '[]'::jsonb)
  ) into v;
  return v;
end $$;

-- 운영 페이지에서 회원을 만든 뒤(따로 연 연결로 가입) 기록만 남김
create or replace function public.admin_note_member_created(p_user_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  perform public.member_check(p_user_id);
  insert into public.audit_log (actor, actor_label, action, target, detail)
  select auth.uid(), public.actor_label(), 'member.create', u.email, jsonb_build_object('name', u.raw_user_meta_data->>'name')
    from auth.users u where u.id = p_user_id;
end $$;

-- 비밀번호 초기화 (고객 앱 규칙: 6자 이상). 비밀번호는 암호화돼 저장되므로 '보기'는 없음
create or replace function public.admin_set_member_password(p_user_id uuid, p_password text)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  perform public.member_check(p_user_id);
  if p_password is null or char_length(p_password) < 6 or char_length(p_password) > 72 then
    raise exception 'WEAK_PASSWORD' using errcode = 'P0001';
  end if;
  update auth.users set encrypted_password = extensions.crypt(p_password, extensions.gen_salt('bf')), updated_at = now()
   where id = p_user_id;
  perform public.staff_end_sessions(p_user_id);
  insert into public.audit_log (actor, actor_label, action, target, detail)
  select auth.uid(), public.actor_label(), 'member.password', u.email, null from auth.users u where u.id = p_user_id;
end $$;

-- 삭제: 계정과 예약이 함께 지워짐(예약 → 계정 cascade). 기내 요청 기록은 남고 예약 연결만 끊김
create or replace function public.admin_delete_member(p_user_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_email text; v_n int;
begin
  perform public.ops_require_admin();
  perform public.member_check(p_user_id);
  select email into v_email from auth.users where id = p_user_id;
  select count(*) into v_n from public.bookings where user_id = p_user_id;
  insert into public.audit_log (actor, actor_label, action, target, detail)
  values (auth.uid(), public.actor_label(), 'member.delete', v_email, jsonb_build_object('bookings', v_n));
  delete from auth.users where id = p_user_id;
end $$;

revoke all on function public.admin_member_list() from public, anon;
revoke all on function public.admin_member_detail(uuid) from public, anon;
revoke all on function public.admin_note_member_created(uuid) from public, anon;
revoke all on function public.admin_set_member_password(uuid, text) from public, anon;
revoke all on function public.admin_delete_member(uuid) from public, anon;
grant execute on function public.admin_member_list() to authenticated;
grant execute on function public.admin_member_detail(uuid) to authenticated;
grant execute on function public.admin_note_member_created(uuid) to authenticated;
grant execute on function public.admin_set_member_password(uuid, text) to authenticated;
grant execute on function public.admin_delete_member(uuid) to authenticated;
