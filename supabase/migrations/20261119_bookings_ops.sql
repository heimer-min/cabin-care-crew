-- CABIN CARE v4 3단계 · 예매 현황 · 결항 예약 변경/취소 · 승무원 기기로 승객 이름이 가지 않게
-- Supabase 대시보드 → SQL Editor → New query 에 전체를 붙여넣고 Run.
-- 먼저 1단계(20261119_ops_flights.sql)·2단계(20261119_crew_assign.sql)가 실행돼 있어야 합니다.
-- 기존 데이터는 지우지 않습니다(요청 표의 탑승객 이름 복사본만 비움 — 이름은 예약 표에 그대로 있음). 여러 번 실행해도 안전합니다.
--
-- 바뀌는 것
--   bookings   : + rebooked_from(결항으로 옮겨 오기 전 운항편) · rebooked_at
--   requests   : 티켓 요청에 탑승객 이름을 더 이상 복사하지 않음(승무원 앱·웹 보드가 받는 데이터에 이름이 없게).
--                이미 복사된 이름도 비움. 운영 관리자는 예약 표(booking_id)로 이름을 알 수 있음
--   cancel_ticket  : 결항편 예약도 승객이 취소 가능
--   rebook_ticket  : (새) 결항편 예약을 같은 노선의 다른 예정 편·좌석으로 변경 (예약번호 그대로, 추가 요금 없음)
--   admin_booking_summary  : (새) 편별 판매·매출·취소·처리 대기 (이름 없음)
--   admin_cancelled_pending: (새) 결항편에 남은 확정 예약 수
--   admin_passenger_list   : (새) 탑승객 명단 — 부를 때마다 변경 기록에 '명단 열람'을 남김
--
-- 앱 영향: 지금 설치된 앱은 그대로 동작한다. 결항 티켓의 변경·취소 버튼은 새 고객 앱에서 보인다.

-- 1) 예약: 변경 기록 칸 ----------------------------------------------------------
alter table public.bookings add column if not exists rebooked_from text;
alter table public.bookings add column if not exists rebooked_at timestamptz;

-- 2) 요청에 탑승객 이름을 복사하지 않음 ------------------------------------------------
create or replace function public.requests_assign_flight()
returns trigger language plpgsql security definer set search_path = public as $$
declare f public.flights; b public.bookings;
begin
  -- 탑승객 이름은 받지도 복사하지도 않는다 (이름은 예약 표에만, v4 3단계)
  new.passenger_name := null;
  -- 고객 앱(티켓): 내 예약인지 확인하고 운항편·기체·좌석을 예약 값으로
  if new.booking_id is not null then
    select * into b from public.bookings where id = new.booking_id;
    if not found or b.user_id is distinct from auth.uid() or b.status <> 'confirmed' then
      raise exception 'BAD_BOOKING' using errcode = 'P0001';
    end if;
    select * into f from public.flights where id = b.flight_uid;
    if f.status <> 'active' then
      raise exception 'NO_ACTIVE_FLIGHT' using errcode = 'P0001';
    end if;
    new.flight_uid := f.id;
    new.flight := f.flight_no;
    new.tail_no := f.tail_no;
    new.seat := b.seat;
    return new;
  end if;
  -- 좌석 QR(웹): 기체 번호로 운항 중인 운항편을 찾음
  if new.tail_no is null or new.tail_no = '' then
    raise exception 'NO_TAIL' using errcode = 'P0001';
  end if;
  new.tail_no := upper(new.tail_no);
  select * into f from public.flights where tail_no = new.tail_no and status = 'active';
  if not found then
    raise exception 'NO_ACTIVE_FLIGHT' using errcode = 'P0001';
  end if;
  new.flight_uid := f.id;
  new.flight := f.flight_no;
  return new;
end $$;

update public.requests set passenger_name = null where passenger_name is not null;

-- 3) 예약 취소: 예정편 + 결항편 -------------------------------------------------------
create or replace function public.cancel_ticket(p_id uuid)
returns public.bookings language plpgsql security definer set search_path = public as $$
declare v_row public.bookings;
begin
  update public.bookings b set status = 'cancelled', cancelled_at = now()
   where b.id = p_id and b.user_id = auth.uid() and b.status = 'confirmed'
     and exists (select 1 from public.flights f where f.id = b.flight_uid and f.status in ('scheduled', 'cancelled'))
  returning * into v_row;
  if not found then raise exception 'CANNOT_CANCEL' using errcode = 'P0001'; end if;
  return v_row;
end $$;

-- 4) 결항 예약 → 다른 편으로 변경 -------------------------------------------------------
--    내 확정 예약이고, 지금 편이 결항, 새 편은 같은 출발·도착의 아직 출발 전 예정 편, 빈 좌석
create or replace function public.rebook_ticket(p_id uuid, p_flight_uid text, p_seat text)
returns public.bookings language plpgsql security definer set search_path = public as $$
declare b public.bookings; f_old public.flights; f_new public.flights; v_row public.bookings;
begin
  if auth.uid() is null then raise exception 'LOGIN_REQUIRED' using errcode = 'P0001'; end if;
  select * into b from public.bookings where id = p_id and user_id = auth.uid() and status = 'confirmed';
  if not found then raise exception 'NOT_REBOOKABLE' using errcode = 'P0001'; end if;
  select * into f_old from public.flights where id = b.flight_uid;
  if f_old.status <> 'cancelled' then raise exception 'NOT_REBOOKABLE' using errcode = 'P0001'; end if;
  select * into f_new from public.flights where id = p_flight_uid;
  if not found or f_new.status <> 'scheduled' or f_new.id = f_old.id
     or f_new.origin is distinct from f_old.origin or f_new.destination is distinct from f_old.destination
     or (f_new.dep_time is not null and f_new.dep_time <= now()) then
    raise exception 'BAD_REBOOK_FLIGHT' using errcode = 'P0001';
  end if;
  p_seat := upper(regexp_replace(coalesce(p_seat, ''), '\s', '', 'g'));
  if not public.valid_seat(p_seat) then raise exception 'BAD_SEAT' using errcode = 'P0001'; end if;
  begin
    update public.bookings
       set flight_uid = f_new.id, seat = p_seat, rebooked_from = f_old.id, rebooked_at = now()
     where id = b.id
    returning * into v_row;
  exception when unique_violation then
    raise exception 'SEAT_TAKEN' using errcode = 'P0001';
  end;
  return v_row;
end $$;
revoke execute on function public.rebook_ticket(uuid, text, text) from public, anon;
grant execute on function public.rebook_ticket(uuid, text, text) to authenticated;

-- 5) 운영 페이지: 예매 현황 -------------------------------------------------------------
-- 편 하나의 요약 (이름 없음 → 열람 기록 남기지 않음)
create or replace function public.admin_booking_summary(p_flight_uid text)
returns table (confirmed int, cancelled int, revenue bigint, pending int, rebooked_in int)
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  return query
    select count(*) filter (where b.status = 'confirmed')::int,
           count(*) filter (where b.status = 'cancelled')::int,
           coalesce(sum(b.price) filter (where b.status = 'confirmed'), 0)::bigint,
           (count(*) filter (where b.status = 'confirmed' and f.status = 'cancelled'))::int,
           count(*) filter (where b.status = 'confirmed' and b.rebooked_from is not null)::int
      from public.flights f left join public.bookings b on b.flight_uid = f.id
     where f.id = p_flight_uid;
end $$;

-- 결항편에 남은 확정 예약 (처리 대기)
create or replace function public.admin_cancelled_pending()
returns table (flight_uid text, flight_no text, flight_date date, pending int)
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  return query
    select f.id, f.flight_no, f.flight_date, count(*)::int
      from public.flights f join public.bookings b on b.flight_uid = f.id and b.status = 'confirmed'
     where f.status = 'cancelled'
     group by f.id, f.flight_no, f.flight_date
     order by f.flight_date, f.flight_no;
end $$;

-- 탑승객 명단 (개인정보) — 부를 때마다 변경 기록에 남긴다. 이 편에서 다른 편으로 옮겨 간 예약도 함께(상태 '변경됨')
create or replace function public.admin_passenger_list(p_flight_uid text)
returns table (seat text, passenger_name text, pnr text, status text, created_at timestamptz,
               cancelled_at timestamptz, rebooked_from text, rebooked_to text, price int)
language plpgsql security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  if not exists (select 1 from public.flights where id = p_flight_uid) then
    raise exception 'NO_FLIGHT' using errcode = 'P0001';
  end if;
  insert into public.audit_log (actor, actor_label, action, target, detail)
  values (auth.uid(), public.actor_label(), 'bookings.view', p_flight_uid, null);
  return query
    select b.seat, b.passenger_name, b.pnr, b.status, b.created_at, b.cancelled_at, b.rebooked_from, null::text, b.price
      from public.bookings b where b.flight_uid = p_flight_uid
    union all
    select b.seat, b.passenger_name, b.pnr, 'rebooked', b.created_at, null, null, b.flight_uid, b.price
      from public.bookings b where b.rebooked_from = p_flight_uid and b.flight_uid <> p_flight_uid
    order by 1;
end $$;

revoke execute on function public.admin_booking_summary(text) from public, anon;
revoke execute on function public.admin_cancelled_pending() from public, anon;
revoke execute on function public.admin_passenger_list(text) from public, anon;
grant execute on function public.admin_booking_summary(text) to authenticated;
grant execute on function public.admin_cancelled_pending() to authenticated;
grant execute on function public.admin_passenger_list(text) to authenticated;

-- 확인: 요청 표에 남은 이름 (0이어야 함)
select count(*) as names_in_requests from public.requests where passenger_name is not null;
