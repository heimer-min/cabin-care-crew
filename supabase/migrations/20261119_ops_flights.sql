-- CABIN CARE v4 1단계 · 항공사 운영 페이지: 운영 관리자 · 노선(정기 스케줄) · 운항편 편성 · 변경 기록
-- Supabase 대시보드 → SQL Editor → New query 에 전체를 붙여넣고 Run.
-- 기존 데이터(운항편·예약·요청)는 지우지 않습니다. 여러 번 실행해도 안전합니다.
-- ⚠️ 2단계(20261119_crew_assign.sql)를 실행한 뒤에 이 파일을 다시 실행했다면, 2단계 파일도 다시 실행하세요
--    (이 파일의 start_flight·변경 기록 함수가 예전 모양으로 돌아가므로).
-- 먼저 프로젝트 폴더에서 `dart run tool/create_admin_account.dart`로 admin01 계정을 만든 뒤 실행하세요
-- (계정이 없으면 명단 넣기만 건너뜀 — 나중에 이 파일을 다시 실행하면 들어감).
--
-- 바뀌는 것
--   admin_profiles : 운영 관리자 명단. 여기에 있는 계정만 운영 페이지에서 편성을 바꿀 수 있다
--   airports       : 공항 시간대 (운항편 출발 시각을 현지 시각으로 계산)
--   routes         : 노선(정기 스케줄). 지금 DB에 있는 시연 노선 7개를 그대로 옮겨 넣음(11/18 ~ 12/31, 매일)
--   aircraft       : + in_service (정비 중이면 배정 불가)
--   flights        : + 상태 'cancelled'(결항), + sched_dep_time(원래 출발 시각, 지연 표시용), + cancelled_at
--   audit_log      : 노선·기체·운항편 변경 기록 (운영 관리자만 읽음)
--   함수           : admin_generate_flights · admin_create_flight · admin_update_flight · admin_cancel_flight
--                    · admin_restore_flight · admin_delete_flight · admin_flight_stats
--   기존 함수 수정 : book_ticket(결항편은 판매 안 함) · start_flight(결항편은 시작 안 함)
--
-- 앱 영향: 승객 웹·고객 앱·승무원 앱은 다시 빌드하지 않아도 그대로 동작한다.
--   (앱은 모르는 상태 'cancelled'를 '종료'로 보여 줌 → 결항편은 '판매 종료'로 보이고 살 수 없음)

-- 1) 운영 관리자 명단 ------------------------------------------------------
create table if not exists public.admin_profiles (
  user_id      uuid primary key references auth.users(id) on delete cascade,
  admin_id     text not null unique check (admin_id ~ '^[a-z0-9_-]{2,20}$'),      -- 로그인 아이디 (admin01)
  display_name text not null check (char_length(display_name) between 1 and 30),
  created_at   timestamptz not null default now()
);
alter table public.admin_profiles enable row level security;
drop policy if exists "own select" on public.admin_profiles;
create policy "own select" on public.admin_profiles for select to authenticated using (user_id = auth.uid());
revoke all on public.admin_profiles from anon, authenticated;
grant select on public.admin_profiles to authenticated;   -- 명단 추가는 SQL Editor에서만

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admin_profiles where user_id = auth.uid())
$$;
revoke execute on function public.is_admin() from public;
grant execute on function public.is_admin() to anon, authenticated;

-- 2) 공항 시간대 ------------------------------------------------------------
create table if not exists public.airports (
  code text primary key check (code ~ '^[A-Z]{3}$'),
  tz   text not null default 'Asia/Seoul'
);
insert into public.airports (code, tz) values
  ('ICN', 'Asia/Seoul'), ('GMP', 'Asia/Seoul'), ('CJU', 'Asia/Seoul'),
  ('NRT', 'Asia/Tokyo'), ('KIX', 'Asia/Tokyo')
on conflict (code) do nothing;
alter table public.airports enable row level security;
drop policy if exists "public read" on public.airports;
create policy "public read" on public.airports for select to anon, authenticated using (true);
drop policy if exists "admin write" on public.airports;
create policy "admin write" on public.airports for all to authenticated using (public.is_admin()) with check (public.is_admin());
revoke all on public.airports from anon, authenticated;
grant select on public.airports to anon, authenticated;
grant insert, update on public.airports to authenticated;

-- 3) 기체: 정비 중 표시 + 운영 관리자만 추가·수정 -----------------------------
alter table public.aircraft add column if not exists in_service boolean not null default true;
drop policy if exists "admin insert" on public.aircraft;
create policy "admin insert" on public.aircraft for insert to authenticated with check (public.is_admin());
drop policy if exists "admin update" on public.aircraft;
create policy "admin update" on public.aircraft for update to authenticated using (public.is_admin()) with check (public.is_admin());
grant insert, update (model, in_service) on public.aircraft to authenticated;

-- 4) 노선(정기 스케줄) -------------------------------------------------------
create table if not exists public.routes (
  flight_no    text primary key check (flight_no ~ '^[A-Z0-9]{2,10}$'),
  origin       text not null references public.airports(code),
  destination  text not null references public.airports(code),
  dep_local    time not null,                                         -- 출발 공항 현지 시각
  duration_min int  not null check (duration_min between 10 and 1200),
  days         int[] not null default '{1,2,3,4,5,6,7}'               -- 운항 요일 (1=월 … 7=일)
               check (days <@ array[1,2,3,4,5,6,7] and cardinality(days) between 1 and 7),
  valid_from   date not null,
  valid_to     date not null,
  default_tail text references public.aircraft(tail_no),
  price        int  not null default 0 check (price >= 0),
  active       boolean not null default true,
  updated_at   timestamptz not null default now(),
  constraint routes_airports_check check (origin <> destination),
  constraint routes_dates_check check (valid_to >= valid_from)
);
alter table public.routes enable row level security;
drop policy if exists "public read" on public.routes;
create policy "public read" on public.routes for select to anon, authenticated using (true);
drop policy if exists "admin write" on public.routes;
create policy "admin write" on public.routes for all to authenticated using (public.is_admin()) with check (public.is_admin());
revoke all on public.routes from anon, authenticated;
grant select on public.routes to anon, authenticated;
grant insert, update, delete on public.routes to authenticated;

drop trigger if exists routes_touch on public.routes;
create trigger routes_touch before update on public.routes
  for each row execute function public.touch_updated_at();

-- 지금 DB에 있는 시연 노선을 그대로 (현지 시각·소요 시간·기체·가격은 기존 운항편과 같음)
insert into public.routes (flight_no, origin, destination, dep_local, duration_min, valid_from, valid_to, default_tail, price)
select v.* from (values
  ('KE901',  'ICN', 'NRT', time '09:00', 145, date '2026-11-18', date '2026-12-31', 'HL8250', 280000),
  ('KE902',  'NRT', 'ICN', time '13:00', 155, date '2026-11-18', date '2026-12-31', 'HL8250', 280000),
  ('KE723',  'ICN', 'KIX', time '10:30', 110, date '2026-11-18', date '2026-12-31', 'HL7788', 250000),
  ('KE724',  'KIX', 'ICN', time '14:00', 120, date '2026-11-18', date '2026-12-31', 'HL7788', 250000),
  ('KE1201', 'GMP', 'CJU', time '08:00',  70, date '2026-11-18', date '2026-12-31', 'HL7777',  89000),
  ('KE1206', 'CJU', 'GMP', time '10:30',  70, date '2026-11-18', date '2026-12-31', 'HL7777',  89000),
  ('ZZ801',  'ICN', 'NRT', time '07:00', 145, date '2026-11-18', date '2026-12-31', 'HLTEST',   1000)
) as v(flight_no, origin, destination, dep_local, duration_min, valid_from, valid_to, default_tail, price)
where exists (select 1 from public.aircraft a where a.tail_no = v.default_tail)
on conflict (flight_no) do nothing;

-- 5) 운항편: 결항 상태 · 원래 출발 시각 ---------------------------------------
alter table public.flights drop constraint if exists flights_status_check;
alter table public.flights add constraint flights_status_check
  check (status in ('scheduled', 'active', 'closed', 'cancelled'));   -- 예정 → 운항 중 → 종료, 또는 결항
alter table public.flights add column if not exists sched_dep_time timestamptz;   -- 처음 정한 출발 시각 (지연 표시용)
alter table public.flights add column if not exists cancelled_at  timestamptz;
update public.flights set sched_dep_time = dep_time where sched_dep_time is null and dep_time is not null;
create index if not exists flights_tail_time_idx on public.flights (tail_no, dep_time);

-- 6) 변경 기록 ----------------------------------------------------------------
create table if not exists public.audit_log (
  id          bigint generated always as identity primary key,
  at          timestamptz not null default now(),
  actor       uuid,
  actor_label text,            -- '김운영 (admin01)' · '김하늘 (crew01)' · '회원' · '로그인 없음'
  action      text not null,   -- 'flights.update' · 'flights.status' · 'routes.insert' · 'flights.generate' …
  target      text,            -- 'KE901-20261119' · 'KE901' · 'HL8250'
  detail      jsonb            -- 바뀐 칸만 {"칸": [이전, 이후]} / 추가·삭제는 행 전체
);
create index if not exists audit_log_at_idx on public.audit_log (at desc);
alter table public.audit_log enable row level security;
drop policy if exists "admin read" on public.audit_log;
create policy "admin read" on public.audit_log for select to authenticated using (public.is_admin());
revoke all on public.audit_log from anon, authenticated;
grant select on public.audit_log to authenticated;   -- 쓰기는 아래 트리거·함수만

create or replace function public.actor_label()
returns text language sql stable security definer set search_path = public as $$
  select coalesce(
    (select display_name || ' (' || admin_id || ')' from public.admin_profiles where user_id = auth.uid()),
    (select display_name || ' (' || crew_id || ')' from public.crew_profiles where user_id = auth.uid()),
    case when auth.uid() is null then '로그인 없음' else '회원' end)
$$;

create or replace function public.audit_row()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_old jsonb; v_new jsonb; v_diff jsonb; v_action text; v_target text;
begin
  -- 정기 스케줄로 한꺼번에 만들 때는 줄마다 남기지 않고 함수가 한 줄로 남긴다
  if tg_op = 'INSERT' and coalesce(current_setting('cabin.bulk', true), '') = '1' then
    return new;
  end if;
  v_action := tg_table_name || '.' || lower(tg_op);
  if tg_op = 'INSERT' then
    v_new := to_jsonb(new); v_diff := v_new;
  elsif tg_op = 'DELETE' then
    v_old := to_jsonb(old); v_diff := v_old;
  else
    v_old := to_jsonb(old); v_new := to_jsonb(new);
    select jsonb_object_agg(n.key, jsonb_build_array(v_old -> n.key, n.value)) into v_diff
      from jsonb_each(v_new) n
     where n.key not in ('updated_at') and (v_old -> n.key) is distinct from n.value;
    if v_diff is null then return new; end if;
    if tg_table_name = 'flights' and v_diff ? 'status' then v_action := 'flights.status'; end if;
  end if;
  v_target := coalesce(v_new ->> 'id', v_old ->> 'id', v_new ->> 'flight_no', v_old ->> 'flight_no',
                       v_new ->> 'tail_no', v_old ->> 'tail_no', v_new ->> 'code', v_old ->> 'code');
  insert into public.audit_log (actor, actor_label, action, target, detail)
  values (auth.uid(), public.actor_label(), v_action, v_target, v_diff);
  return coalesce(new, old);
end $$;

drop trigger if exists audit_routes on public.routes;
create trigger audit_routes after insert or update or delete on public.routes
  for each row execute function public.audit_row();
drop trigger if exists audit_aircraft on public.aircraft;
create trigger audit_aircraft after insert or update or delete on public.aircraft
  for each row execute function public.audit_row();
drop trigger if exists audit_flights on public.flights;
create trigger audit_flights after insert or update or delete on public.flights
  for each row execute function public.audit_row();

-- 7) 운영 함수 (모두 운영 관리자만) -------------------------------------------
create or replace function public.ops_require_admin()
returns void language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'ADMIN_ONLY' using errcode = 'P0001'; end if;
end $$;

-- 같은 기체가 겹치는 시간에 다른 운항편(예정·운항 중)에 배정돼 있으면 그 운항편 id
create or replace function public.ops_tail_conflict(p_tail text, p_dep timestamptz, p_arr timestamptz, p_except text)
returns text language sql stable security definer set search_path = public as $$
  select id from public.flights
   where tail_no = p_tail and status in ('scheduled', 'active') and id is distinct from p_except
     and dep_time is not null and arr_time is not null
     and dep_time < p_arr and arr_time > p_dep
   order by dep_time limit 1
$$;

create or replace function public.ops_check_tail(p_tail text, p_dep timestamptz, p_arr timestamptz, p_except text)
returns void language plpgsql stable security definer set search_path = public as $$
declare v_busy text;
begin
  if not exists (select 1 from public.aircraft where tail_no = p_tail) then
    raise exception 'BAD_TAIL_NO' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.aircraft where tail_no = p_tail and in_service) then
    raise exception 'TAIL_UNAVAILABLE' using errcode = 'P0001';
  end if;
  v_busy := public.ops_tail_conflict(p_tail, p_dep, p_arr, p_except);
  if v_busy is not null then raise exception 'TAIL_OVERLAP:%', v_busy using errcode = 'P0001'; end if;
end $$;

-- 현지 날짜·시각 → 실제 시각 (출발 공항 시간대 기준)
create or replace function public.ops_local_time(p_date date, p_time time, p_airport text, p_day_offset int default 0)
returns timestamptz language sql stable security definer set search_path = public as $$
  select ((p_date + p_day_offset) + p_time)
         at time zone coalesce((select tz from public.airports where code = p_airport), 'Asia/Seoul')
$$;

-- 정기 스케줄로 운항편 만들기: 기간 안의 운항 요일마다 '예정' 운항편 (이미 있는 날짜는 건너뜀). 만든 수를 돌려줌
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
                                  origin, destination, dep_time, arr_time, sched_dep_time, price)
      values (v_id, r.flight_no, d, r.default_tail, 'scheduled', now(),
              r.origin, r.destination, v_dep, v_arr, v_dep, r.price);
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

-- 임시편 만들기 (노선에 없는 편명도 가능)
create or replace function public.admin_create_flight(
  p_flight_no text, p_date date, p_origin text, p_destination text,
  p_dep_local time, p_duration_min int, p_tail text, p_price int)
returns public.flights language plpgsql security definer set search_path = public as $$
declare v_id text; v_dep timestamptz; v_arr timestamptz; v_row public.flights;
begin
  perform public.ops_require_admin();
  p_flight_no := upper(regexp_replace(coalesce(p_flight_no, ''), '[^A-Za-z0-9]', '', 'g'));
  p_tail := upper(coalesce(p_tail, ''));
  if p_flight_no !~ '^[A-Z0-9]{2,10}$' then raise exception 'BAD_FLIGHT_NO' using errcode = 'P0001'; end if;
  if p_date is null or p_dep_local is null then raise exception 'BAD_DATE' using errcode = 'P0001'; end if;
  if p_origin = p_destination or not exists (select 1 from public.airports where code = p_origin)
     or not exists (select 1 from public.airports where code = p_destination) then
    raise exception 'BAD_AIRPORT' using errcode = 'P0001';
  end if;
  if p_duration_min is null or p_duration_min not between 10 and 1200 then raise exception 'BAD_DURATION' using errcode = 'P0001'; end if;
  if p_price is null or p_price < 0 then raise exception 'BAD_PRICE' using errcode = 'P0001'; end if;
  v_id := p_flight_no || '-' || to_char(p_date, 'YYYYMMDD');
  if exists (select 1 from public.flights where id = v_id) then raise exception 'FLIGHT_EXISTS' using errcode = 'P0001'; end if;
  v_dep := public.ops_local_time(p_date, p_dep_local, p_origin);
  v_arr := v_dep + make_interval(mins => p_duration_min);
  perform public.ops_check_tail(p_tail, v_dep, v_arr, v_id);
  insert into public.flights (id, flight_no, flight_date, tail_no, status, started_at,
                              origin, destination, dep_time, arr_time, sched_dep_time, price)
  values (v_id, p_flight_no, p_date, p_tail, 'scheduled', now(),
          p_origin, p_destination, v_dep, v_arr, v_dep, p_price)
  returning * into v_row;
  return v_row;
end $$;

-- 예정 운항편 수정: 기체 · 출발(현지 시각, 다음 날이면 p_dep_day_offset = 1) · 소요 시간 · 가격
-- 출발을 늦추면 sched_dep_time(원래 시각)은 그대로 → 화면에 '지연 +N분'
create or replace function public.admin_update_flight(
  p_id text, p_tail text, p_dep_local time, p_dep_day_offset int, p_duration_min int, p_price int)
returns public.flights language plpgsql security definer set search_path = public as $$
declare f public.flights; v_dep timestamptz; v_arr timestamptz; v_row public.flights;
begin
  perform public.ops_require_admin();
  select * into f from public.flights where id = p_id;
  if not found then raise exception 'NO_FLIGHT' using errcode = 'P0001'; end if;
  if f.status <> 'scheduled' then raise exception 'NOT_SCHEDULED' using errcode = 'P0001'; end if;
  if f.origin is null then raise exception 'NO_SCHEDULE' using errcode = 'P0001'; end if;
  if p_duration_min is null or p_duration_min not between 10 and 1200 then raise exception 'BAD_DURATION' using errcode = 'P0001'; end if;
  if p_price is null or p_price < 0 then raise exception 'BAD_PRICE' using errcode = 'P0001'; end if;
  if coalesce(p_dep_day_offset, 0) not between 0 and 1 then raise exception 'BAD_DATE' using errcode = 'P0001'; end if;
  p_tail := upper(coalesce(p_tail, ''));
  v_dep := public.ops_local_time(f.flight_date, p_dep_local, f.origin, coalesce(p_dep_day_offset, 0));
  v_arr := v_dep + make_interval(mins => p_duration_min);
  perform public.ops_check_tail(p_tail, v_dep, v_arr, f.id);
  update public.flights
     set tail_no = p_tail, dep_time = v_dep, arr_time = v_arr, price = p_price,
         sched_dep_time = coalesce(sched_dep_time, v_dep)
   where id = f.id
  returning * into v_row;
  return v_row;
end $$;

-- 결항 처리 (예정만). 예약은 그대로 남는다 — 예약 처리는 3단계
create or replace function public.admin_cancel_flight(p_id text)
returns public.flights language plpgsql security definer set search_path = public as $$
declare v_row public.flights;
begin
  perform public.ops_require_admin();
  update public.flights set status = 'cancelled', cancelled_at = now()
   where id = p_id and status = 'scheduled'
  returning * into v_row;
  if not found then raise exception 'NOT_SCHEDULED' using errcode = 'P0001'; end if;
  return v_row;
end $$;

-- 결항 취소 → 다시 예정 (그 사이 기체가 다른 편에 배정됐으면 거절)
create or replace function public.admin_restore_flight(p_id text)
returns public.flights language plpgsql security definer set search_path = public as $$
declare f public.flights; v_row public.flights;
begin
  perform public.ops_require_admin();
  select * into f from public.flights where id = p_id;
  if not found or f.status <> 'cancelled' then raise exception 'NOT_CANCELLED' using errcode = 'P0001'; end if;
  if f.dep_time is not null and f.arr_time is not null then
    perform public.ops_check_tail(f.tail_no, f.dep_time, f.arr_time, f.id);
  end if;
  update public.flights set status = 'scheduled', cancelled_at = null where id = p_id
  returning * into v_row;
  return v_row;
end $$;

-- 삭제: 예정·결항이고 예약·요청이 하나도 없을 때만 (잘못 만든 편 정리용)
create or replace function public.admin_delete_flight(p_id text)
returns void language plpgsql security definer set search_path = public as $$
declare f public.flights;
begin
  perform public.ops_require_admin();
  select * into f from public.flights where id = p_id;
  if not found then raise exception 'NO_FLIGHT' using errcode = 'P0001'; end if;
  if f.status not in ('scheduled', 'cancelled') then raise exception 'NOT_SCHEDULED' using errcode = 'P0001'; end if;
  if exists (select 1 from public.bookings where flight_uid = p_id)
     or exists (select 1 from public.requests where flight_uid = p_id) then
    raise exception 'HAS_BOOKINGS' using errcode = 'P0001';
  end if;
  delete from public.flights where id = p_id;
end $$;

-- 운항편별 판매 수 (이름은 주지 않음 — 탑승객 명단은 3단계)
create or replace function public.admin_flight_stats(p_from date, p_to date)
returns table (flight_uid text, booked int) language plpgsql stable security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  return query
    select b.flight_uid, count(*)::int from public.bookings b
      join public.flights f on f.id = b.flight_uid
     where b.status = 'confirmed' and f.flight_date between p_from and p_to
     group by b.flight_uid;
end $$;

-- 운영 함수는 로그인한 계정만 부를 수 있고, 안에서 운영 관리자인지 다시 확인한다
revoke execute on function public.ops_require_admin() from public, anon, authenticated;
revoke execute on function public.ops_tail_conflict(text, timestamptz, timestamptz, text) from public, anon, authenticated;
revoke execute on function public.ops_check_tail(text, timestamptz, timestamptz, text) from public, anon, authenticated;
revoke execute on function public.ops_local_time(date, time, text, int) from public, anon, authenticated;
revoke execute on function public.actor_label() from public, anon, authenticated;
revoke execute on function public.audit_row() from public, anon, authenticated;
revoke execute on function public.admin_generate_flights(date, date, text[]) from public, anon;
revoke execute on function public.admin_create_flight(text, date, text, text, time, int, text, int) from public, anon;
revoke execute on function public.admin_update_flight(text, text, time, int, int, int) from public, anon;
revoke execute on function public.admin_cancel_flight(text) from public, anon;
revoke execute on function public.admin_restore_flight(text) from public, anon;
revoke execute on function public.admin_delete_flight(text) from public, anon;
revoke execute on function public.admin_flight_stats(date, date) from public, anon;
grant execute on function public.admin_generate_flights(date, date, text[]) to authenticated;
grant execute on function public.admin_create_flight(text, date, text, text, time, int, text, int) to authenticated;
grant execute on function public.admin_update_flight(text, text, time, int, int, int) to authenticated;
grant execute on function public.admin_cancel_flight(text) to authenticated;
grant execute on function public.admin_restore_flight(text) to authenticated;
grant execute on function public.admin_delete_flight(text) to authenticated;
grant execute on function public.admin_flight_stats(date, date) to authenticated;

-- 8) 기존 함수: 결항편은 팔지 않고, 승무원이 시작할 수도 없게 -----------------------
create or replace function public.book_ticket(p_flight_uid text, p_seat text, p_name text)
returns public.bookings language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  f public.flights;
  v_row public.bookings;
  v_pnr text;
  chars constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';   -- 헷갈리는 I·O·0·1 제외
begin
  if v_uid is null then raise exception 'LOGIN_REQUIRED' using errcode = 'P0001'; end if;
  p_seat := upper(regexp_replace(coalesce(p_seat, ''), '\s', '', 'g'));
  p_name := btrim(coalesce(p_name, ''));
  if char_length(p_name) not between 1 and 40 then raise exception 'BAD_NAME' using errcode = 'P0001'; end if;
  if not public.valid_seat(p_seat) then raise exception 'BAD_SEAT' using errcode = 'P0001'; end if;
  select * into f from public.flights where id = p_flight_uid;
  if not found or f.status in ('closed', 'cancelled') then raise exception 'FLIGHT_NOT_OPEN' using errcode = 'P0001'; end if;
  loop
    select string_agg(substr(chars, 1 + floor(random() * length(chars))::int, 1), '') into v_pnr
      from generate_series(1, 6);
    exit when not exists (select 1 from public.bookings where pnr = v_pnr);
  end loop;
  begin
    insert into public.bookings (pnr, user_id, flight_uid, seat, passenger_name, price)
    values (v_pnr, v_uid, f.id, p_seat, p_name, coalesce(f.price, 0))
    returning * into v_row;
  exception when unique_violation then
    raise exception 'SEAT_TAKEN' using errcode = 'P0001';
  end;
  return v_row;
end $$;

create or replace function public.start_flight(
  p_flight_no text, p_flight_date date, p_tail_no text, p_replace boolean default false)
returns public.flights language plpgsql security definer set search_path = public as $$
declare v_id text; v_cur public.flights; v_row public.flights;
begin
  p_flight_no := upper(regexp_replace(coalesce(p_flight_no, ''), '[^A-Za-z0-9]', '', 'g'));
  p_tail_no   := upper(regexp_replace(coalesce(p_tail_no, ''), '[^A-Za-z0-9-]', '', 'g'));
  if p_flight_no !~ '^[A-Z0-9]{2,10}$' then raise exception 'BAD_FLIGHT_NO' using errcode = 'P0001'; end if;
  if p_tail_no !~ '^[A-Z0-9-]{2,10}$' then raise exception 'BAD_TAIL_NO' using errcode = 'P0001'; end if;
  if p_flight_date is null then raise exception 'BAD_DATE' using errcode = 'P0001'; end if;
  v_id := p_flight_no || '-' || to_char(p_flight_date, 'YYYYMMDD');
  if exists (select 1 from public.flights where id = v_id and status = 'cancelled') then
    raise exception 'FLIGHT_CANCELLED' using errcode = 'P0001';
  end if;

  insert into public.aircraft (tail_no) values (p_tail_no) on conflict do nothing;

  select * into v_cur from public.flights where tail_no = p_tail_no and status = 'active';
  if found and v_cur.id <> v_id then
    if not p_replace then
      raise exception 'TAIL_BUSY:%', v_cur.id using errcode = 'P0001';
    end if;
    update public.flights set status = 'closed', ended_at = now() where id = v_cur.id;
  end if;

  -- 같은 운항편이 다른 기체에서 운항 중이었으면(기체 교체) 이 기체로 옮긴다
  -- 예정·종료됐던 운항편을 시작하면 시작 시각을 새로 (승객 웹은 이 시각 이전 요청을 숨김)
  insert into public.flights (id, flight_no, flight_date, tail_no, status, started_at)
  values (v_id, p_flight_no, p_flight_date, p_tail_no, 'active', now())
  on conflict (id) do update
    set tail_no = excluded.tail_no, status = 'active', ended_at = null,
        started_at = case when flights.status <> 'active' then now() else flights.started_at end
  returning * into v_row;
  return v_row;
end $$;

-- 9) 운영 관리자 시연 계정을 명단에 (계정이 있을 때만, 이미 있으면 그대로) ---------------
insert into public.admin_profiles (user_id, admin_id, display_name)
select u.id, 'admin01', '김운영' from auth.users u where u.email = 'admin01@ops.cabincare.test'
on conflict (user_id) do nothing;

-- 확인
select admin_id, display_name from public.admin_profiles;
select flight_no, origin, destination, dep_local, duration_min, default_tail, price from public.routes order by flight_no;
