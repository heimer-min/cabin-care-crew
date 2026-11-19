-- v4.9 비즈니스석 가격 · 매출 집계 · 직원 상세(요청 처리 기록)
-- 20261121_members.sql 다음에 실행. 여러 번 실행해도 됨.

-- 1) 좌석 등급: 1~6열 비즈니스, 나머지 일반석 (packages/cabin_core cabin_layout.dart 와 같음) ---------
create or replace function public.seat_cabin(s text)
returns text language sql immutable as $$
  select case when s ~ '^[1-6][A-Z]$' then 'business' else 'economy' end
$$;
grant execute on function public.seat_cabin(text) to anon, authenticated;

-- 2) 비즈니스석 가격 칸 (일반석 = 기존 price). 비어 있던 것은 일반석의 3배(천 원 단위)로 채움 --------------
alter table public.routes  add column if not exists business_price int check (business_price >= 0);
alter table public.flights add column if not exists business_price int check (business_price >= 0);
update public.routes  set business_price = round(price * 3 / 1000.0) * 1000 where business_price is null;
update public.flights set business_price = round(coalesce(price, 0) * 3 / 1000.0) * 1000 where business_price is null and price is not null;

-- 3) 티켓 사기: 좌석 등급에 맞는 가격 ------------------------------------------------------
create or replace function public.book_ticket(p_flight_uid text, p_seat text, p_name text)
returns public.bookings language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  f public.flights;
  v_row public.bookings;
  v_pnr text;
  v_price int;
  chars constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';   -- 헷갈리는 I·O·0·1 제외
begin
  if v_uid is null then raise exception 'LOGIN_REQUIRED' using errcode = 'P0001'; end if;
  p_seat := upper(regexp_replace(coalesce(p_seat, ''), '\s', '', 'g'));
  p_name := btrim(coalesce(p_name, ''));
  if char_length(p_name) not between 1 and 40 then raise exception 'BAD_NAME' using errcode = 'P0001'; end if;
  if not public.valid_seat(p_seat) then raise exception 'BAD_SEAT' using errcode = 'P0001'; end if;
  select * into f from public.flights where id = p_flight_uid;
  if not found or f.status in ('closed', 'cancelled') then raise exception 'FLIGHT_NOT_OPEN' using errcode = 'P0001'; end if;
  v_price := case when public.seat_cabin(p_seat) = 'business'
                  then coalesce(f.business_price, coalesce(f.price, 0) * 3) else coalesce(f.price, 0) end;
  loop
    select string_agg(substr(chars, 1 + floor(random() * length(chars))::int, 1), '') into v_pnr
      from generate_series(1, 6);
    exit when not exists (select 1 from public.bookings where pnr = v_pnr);
  end loop;
  begin
    insert into public.bookings (pnr, user_id, flight_uid, seat, passenger_name, price)
    values (v_pnr, v_uid, f.id, p_seat, p_name, v_price)
    returning * into v_row;
  exception when unique_violation then
    raise exception 'SEAT_TAKEN' using errcode = 'P0001';
  end;
  return v_row;
end $$;
revoke execute on function public.book_ticket(text, text, text) from public, anon;
grant execute on function public.book_ticket(text, text, text) to authenticated;

-- 3-1) 예약 변경: 같은 좌석 등급끼리만
create or replace function public.rebook_ticket(p_id uuid, p_flight_uid text, p_seat text)
returns public.bookings language plpgsql security definer set search_path = public as $$
declare b public.bookings; f_old public.flights; f_new public.flights; v_row public.bookings; v_kind text;
begin
  if auth.uid() is null then raise exception 'LOGIN_REQUIRED' using errcode = 'P0001'; end if;
  select * into b from public.bookings where id = p_id and user_id = auth.uid() and status = 'confirmed';
  if not found then raise exception 'NOT_REBOOKABLE' using errcode = 'P0001'; end if;
  select * into f_old from public.flights where id = b.flight_uid;
  if f_old.status = 'cancelled' then
    v_kind := 'cancel';
  elsif f_old.status = 'scheduled' and (f_old.dep_time is null or f_old.dep_time > now()) then
    v_kind := 'change';   -- 승객이 스스로 바꿈 (출발 전까지)
  else
    raise exception 'NOT_REBOOKABLE' using errcode = 'P0001';
  end if;
  select * into f_new from public.flights where id = p_flight_uid;
  if not found or f_new.status <> 'scheduled' or f_new.id = f_old.id
     or f_new.origin is distinct from f_old.origin or f_new.destination is distinct from f_old.destination
     or (f_new.dep_time is not null and f_new.dep_time <= now()) then
    raise exception 'BAD_REBOOK_FLIGHT' using errcode = 'P0001';
  end if;
  p_seat := upper(regexp_replace(coalesce(p_seat, ''), '\s', '', 'g'));
  if not public.valid_seat(p_seat) then raise exception 'BAD_SEAT' using errcode = 'P0001'; end if;
  -- 좌석 등급은 그대로 (값이 다른 등급으로 공짜로 옮기지 않음, v4.9)
  if public.seat_cabin(p_seat) <> public.seat_cabin(b.seat) then raise exception 'CABIN_MISMATCH' using errcode = 'P0001'; end if;
  begin
    update public.bookings
       set flight_uid = f_new.id, seat = p_seat, rebooked_from = f_old.id, rebooked_at = now(), rebook_kind = v_kind
     where id = b.id
    returning * into v_row;
  exception when unique_violation then
    raise exception 'SEAT_TAKEN' using errcode = 'P0001';
  end;
  return v_row;
end $$;
revoke execute on function public.rebook_ticket(uuid, text, text) from public, anon;
grant execute on function public.rebook_ticket(uuid, text, text) to authenticated;

-- 4) 운항편 만들기·수정·정기 생성에 비즈니스 가격 --------------------------------------------
drop function if exists public.admin_create_flight(text, date, text, text, time, int, text, int);
create or replace function public.admin_create_flight(
  p_flight_no text, p_date date, p_origin text, p_destination text,
  p_dep_local time, p_duration_min int, p_tail text, p_price int, p_business_price int default null)
returns public.flights language plpgsql security definer set search_path = public as $$
declare v_id text; v_dep timestamptz; v_arr timestamptz; v_row public.flights;
begin
  perform public.ops_require_admin();
  p_flight_no := upper(regexp_replace(coalesce(p_flight_no, ''), '[^A-Za-z0-9]', '', 'g'));
  p_tail := upper(coalesce(p_tail, ''));
  if not public.valid_flight_no(p_flight_no) then raise exception 'BAD_FLIGHT_NO' using errcode = 'P0001'; end if;
  if p_date is null or p_dep_local is null then raise exception 'BAD_DATE' using errcode = 'P0001'; end if;
  if p_origin = p_destination or not exists (select 1 from public.airports where code = p_origin)
     or not exists (select 1 from public.airports where code = p_destination) then
    raise exception 'BAD_AIRPORT' using errcode = 'P0001';
  end if;
  if p_duration_min is null or p_duration_min not between 10 and 1200 then raise exception 'BAD_DURATION' using errcode = 'P0001'; end if;
  if p_price is null or p_price < 0 or coalesce(p_business_price, 0) < 0 then raise exception 'BAD_PRICE' using errcode = 'P0001'; end if;
  v_id := p_flight_no || '-' || to_char(p_date, 'YYYYMMDD');
  if exists (select 1 from public.flights where id = v_id) then raise exception 'FLIGHT_EXISTS' using errcode = 'P0001'; end if;
  v_dep := public.ops_local_time(p_date, p_dep_local, p_origin);
  v_arr := v_dep + make_interval(mins => p_duration_min);
  perform public.ops_check_tail(p_tail, v_dep, v_arr, v_id);
  insert into public.flights (id, flight_no, flight_date, tail_no, status, started_at,
                              origin, destination, dep_time, arr_time, sched_dep_time, price, business_price)
  values (v_id, p_flight_no, p_date, p_tail, 'scheduled', now(),
          p_origin, p_destination, v_dep, v_arr, v_dep, p_price, coalesce(p_business_price, p_price * 3))
  returning * into v_row;
  return v_row;
end $$;

drop function if exists public.admin_update_flight(text, text, time, int, int, int);
create or replace function public.admin_update_flight(
  p_id text, p_tail text, p_dep_local time, p_dep_day_offset int, p_duration_min int, p_price int, p_business_price int default null)
returns public.flights language plpgsql security definer set search_path = public as $$
declare f public.flights; v_dep timestamptz; v_arr timestamptz; v_row public.flights;
begin
  perform public.ops_require_admin();
  select * into f from public.flights where id = p_id;
  if not found then raise exception 'NO_FLIGHT' using errcode = 'P0001'; end if;
  if f.status <> 'scheduled' then raise exception 'NOT_SCHEDULED' using errcode = 'P0001'; end if;
  if f.origin is null then raise exception 'NO_SCHEDULE' using errcode = 'P0001'; end if;
  if p_duration_min is null or p_duration_min not between 10 and 1200 then raise exception 'BAD_DURATION' using errcode = 'P0001'; end if;
  if p_price is null or p_price < 0 or coalesce(p_business_price, 0) < 0 then raise exception 'BAD_PRICE' using errcode = 'P0001'; end if;
  if coalesce(p_dep_day_offset, 0) not between 0 and 1 then raise exception 'BAD_DATE' using errcode = 'P0001'; end if;
  p_tail := upper(coalesce(p_tail, ''));
  v_dep := public.ops_local_time(f.flight_date, p_dep_local, f.origin, coalesce(p_dep_day_offset, 0));
  v_arr := v_dep + make_interval(mins => p_duration_min);
  perform public.ops_check_tail(p_tail, v_dep, v_arr, f.id);
  update public.flights
     set tail_no = p_tail, dep_time = v_dep, arr_time = v_arr, price = p_price,
         business_price = coalesce(p_business_price, business_price, p_price * 3),
         sched_dep_time = coalesce(sched_dep_time, f.dep_time, v_dep)
   where id = f.id
  returning * into v_row;
  return v_row;
end $$;

create or replace function public.admin_generate_flights(p_from date, p_to date, p_flight_nos text[] default null)
returns int language plpgsql security definer set search_path = public as $$
declare r public.routes; d date; v_id text; v_dep timestamptz; v_arr timestamptz; v_n int := 0; v_made text[] := '{}';
begin
  perform public.ops_require_admin();
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 30 then
    raise exception 'BAD_RANGE' using errcode = 'P0001';
  end if;
  perform set_config('cabin.bulk', '1', true);
  for r in select * from public.routes
            where active and (p_flight_nos is null or flight_no = any (p_flight_nos))
            order by flight_no loop
    for d in select g::date from generate_series(greatest(p_from, r.valid_from), least(p_to, r.valid_to), interval '1 day') g loop
      continue when not (extract(isodow from d)::int = any (r.days));
      v_id := r.flight_no || '-' || to_char(d, 'YYYYMMDD');
      continue when exists (select 1 from public.flights where id = v_id);
      if r.default_tail is null then
        raise exception 'NO_DEFAULT_TAIL:%', r.flight_no using errcode = 'P0001';
      end if;
      v_dep := public.ops_local_time(d, r.dep_local, r.origin);
      v_arr := v_dep + make_interval(mins => r.duration_min);
      perform public.ops_check_tail(r.default_tail, v_dep, v_arr, v_id);
      insert into public.flights (id, flight_no, flight_date, tail_no, status, started_at,
                                  origin, destination, dep_time, arr_time, sched_dep_time, price, business_price)
      values (v_id, r.flight_no, d, r.default_tail, 'scheduled', now(),
              r.origin, r.destination, v_dep, v_arr, v_dep, r.price, coalesce(r.business_price, r.price * 3));
      v_n := v_n + 1;
      v_made := v_made || v_id;
    end loop;
  end loop;
  perform set_config('cabin.bulk', '', true);
  if v_n > 0 then
    insert into public.audit_log (actor, actor_label, action, target, detail)
    values (auth.uid(), public.actor_label(), 'flights.generate',
            to_char(p_from, 'MM/DD') || ' ~ ' || to_char(p_to, 'MM/DD'),
            jsonb_build_object('count', v_n, 'flights', to_jsonb(v_made)));
  end if;
  return v_n;
end $$;
revoke execute on function public.admin_generate_flights(date, date, text[]) from public, anon;
revoke execute on function public.admin_create_flight(text, date, text, text, time, int, text, int, int) from public, anon;
revoke execute on function public.admin_update_flight(text, text, time, int, int, int, int) from public, anon;
grant execute on function public.admin_generate_flights(date, date, text[]) to authenticated;
grant execute on function public.admin_create_flight(text, date, text, text, time, int, text, int, int) to authenticated;
grant execute on function public.admin_update_flight(text, text, time, int, int, int, int) to authenticated;

-- 5) 매출 (대시보드) — 확정 예약 금액, 구매한 날(한국 날짜) 기준, 점검용 편(ZZ…) 제외 --------------
create or replace function public.admin_sales(p_from date, p_to date)
returns table (day date, cabin text, tickets int, revenue bigint)
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  return query
    select (b.created_at at time zone 'Asia/Seoul')::date, public.seat_cabin(b.seat), count(*)::int, sum(b.price)::bigint
      from public.bookings b
     where b.status = 'confirmed' and b.flight_uid not like 'ZZ%'
       and (b.created_at at time zone 'Asia/Seoul')::date between p_from and p_to
     group by 1, 2 order by 1, 2;
end $$;

create or replace function public.admin_sales_total()
returns table (tickets int, revenue bigint, business bigint, economy bigint, cancelled int)
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  return query
    select count(*) filter (where b.status = 'confirmed')::int,
           coalesce(sum(b.price) filter (where b.status = 'confirmed'), 0)::bigint,
           coalesce(sum(b.price) filter (where b.status = 'confirmed' and public.seat_cabin(b.seat) = 'business'), 0)::bigint,
           coalesce(sum(b.price) filter (where b.status = 'confirmed' and public.seat_cabin(b.seat) = 'economy'), 0)::bigint,
           count(*) filter (where b.status = 'cancelled')::int
      from public.bookings b where b.flight_uid not like 'ZZ%';
end $$;
revoke all on function public.admin_sales(date, date) from public, anon;
revoke all on function public.admin_sales_total() from public, anon;
grant execute on function public.admin_sales(date, date) to authenticated;
grant execute on function public.admin_sales_total() to authenticated;

-- 6) 요청을 처리한 승무원 계정 기록 (예전엔 이름 글자만 남음) ---------------------------------
--    로그인한 승무원이 상태를 바꾸면 그 계정 id를 남긴다. 예전 요청은 이름(handled_by)으로 맞춰 본다
alter table public.requests add column if not exists handled_uid uuid;
create or replace function public.requests_mark_handler()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status is distinct from old.status and auth.uid() is not null
     and exists (select 1 from public.crew_profiles where user_id = auth.uid()) then
    new.handled_uid := auth.uid();
  end if;
  return new;
end $$;
drop trigger if exists requests_mark_handler on public.requests;
create trigger requests_mark_handler before update on public.requests
  for each row execute function public.requests_mark_handler();

-- 7) 직원 상세: 계정 + (승무원) 비행·요청 처리 기록 + (관리자) 최근 변경 ------------------------
create or replace function public.admin_staff_detail(p_user_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_kind text; v_name text; v jsonb;
begin
  perform public.ops_require_admin();
  v_kind := public.staff_kind(p_user_id);
  if v_kind is null then raise exception 'NOT_STAFF' using errcode = 'P0001'; end if;
  v_name := coalesce((select display_name from public.crew_profiles where user_id = p_user_id),
                     (select display_name from public.admin_profiles where user_id = p_user_id));
  with mine as (   -- 이 사람이 처리한 요청: 계정 id로, 예전 요청은 이름으로
    select r.* from public.requests r
     where r.handled_uid = p_user_id
        or (v_kind = 'crew' and r.handled_uid is null and r.handled_by = v_name)
  )
  select jsonb_build_object(
    'profile', (select to_jsonb(s) from public.admin_staff_list() s where s.user_id = p_user_id),
    'flights', coalesce((select jsonb_agg(jsonb_build_object(
        'flight_uid', f.id, 'flight_no', f.flight_no, 'flight_date', f.flight_date, 'tail_no', f.tail_no,
        'origin', f.origin, 'destination', f.destination, 'dep_time', f.dep_time, 'arr_time', f.arr_time, 'status', f.status,
        'is_purser', a.is_purser, 'zone_from', a.zone_from, 'zone_to', a.zone_to,
        'done', (select count(*) from mine m where m.flight_uid = f.id and m.status = 'done'),
        'flight_requests', (select count(*) from public.requests r where r.flight_uid = f.id))
        order by f.dep_time desc nulls last)
      from public.crew_assignments a join public.flights f on f.id = a.flight_uid where a.user_id = p_user_id), '[]'::jsonb),
    'requests', coalesce((select jsonb_agg(jsonb_build_object(
        'id', m.id, 'flight_uid', m.flight_uid, 'seat', m.seat, 'category', m.category, 'category_label', m.category_label,
        'item', m.item, 'quantity', m.quantity, 'meal', m.meal, 'items', m.items, 'note', m.note, 'status', m.status,
        'created_at', m.created_at, 'updated_at', m.updated_at) order by m.created_at desc)
      from (select * from mine order by created_at desc limit 500) m), '[]'::jsonb),
    'audit', coalesce((select jsonb_agg(jsonb_build_object('at', l.at, 'action', l.action, 'target', l.target) order by l.at desc)
      from (select * from public.audit_log where actor = p_user_id order by at desc limit 30) l), '[]'::jsonb)
  ) into v;
  return v;
end $$;
revoke all on function public.admin_staff_detail(uuid) from public, anon;
grant execute on function public.admin_staff_detail(uuid) to authenticated;
