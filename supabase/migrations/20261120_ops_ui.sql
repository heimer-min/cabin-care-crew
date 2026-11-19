-- v4.5 운영 페이지 개편 (UI_SPEC 6장, DESIGN_V4 12장)
-- 앞 마이그레이션(ops_flights → crew_assign → bookings_ops → catalog_status)을 모두 실행한 뒤 실행. 여러 번 실행해도 됨.
--  1) 탑승객 명단: 열람 기록을 남기지 않음 (명단은 화면에서 바로 보임)
--  2) 승무원 편성 한 번에 저장: admin_save_flight_crew (구역을 서로 바꿔도 겹침 오류 없이)
--  3) 편명 규칙: 항공사 코드 2자리 + 숫자 1~4자리 + 접미 문자 0~1개 (KE901, KE9901, KE901D)
--     같은 날 같은 편명은 1편(운항편 id = 편명-날짜, 이미 그렇게 되어 있음)
--  4) 정기 스케줄 기간(시즌): 같은 편명이 기간별로 시각이 다를 수 있게 (기간은 겹치면 안 됨)

-- 1) 탑승객 명단 -------------------------------------------------------------
create or replace function public.admin_passenger_list(p_flight_uid text)
returns table (seat text, passenger_name text, pnr text, status text, created_at timestamptz,
               cancelled_at timestamptz, rebooked_from text, rebooked_to text, price int)
language plpgsql security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  if not exists (select 1 from public.flights where id = p_flight_uid) then
    raise exception 'NO_FLIGHT' using errcode = 'P0001';
  end if;
  return query
    select b.seat, b.passenger_name, b.pnr, b.status, b.created_at, b.cancelled_at, b.rebooked_from, null::text, b.price
      from public.bookings b where b.flight_uid = p_flight_uid
    union all
    select b.seat, b.passenger_name, b.pnr, 'rebooked', b.created_at, null, null, b.flight_uid, b.price
      from public.bookings b where b.rebooked_from = p_flight_uid and b.flight_uid <> p_flight_uid
    order by 1;
end $$;

-- 2) 승무원 편성 한 번에 저장 ---------------------------------------------------
-- p_crew: [{"user_id": "...", "is_purser": true, "zone_from": 4, "zone_to": 24}, …] = 이 편의 최종 편성 전체
-- 목록에 없는 배치는 빼고, 있는 것은 고치거나 더한다. 한 거래(transaction)라 중간에 실패하면 아무것도 바뀌지 않음.
create or replace function public.admin_save_flight_crew(p_flight_uid text, p_crew jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare e jsonb; v_uid uuid; v_from int; v_to int; v_n int := 0; v_before jsonb; v_after jsonb;
begin
  perform public.ops_require_admin();
  if not exists (select 1 from public.flights where id = p_flight_uid) then
    raise exception 'NO_FLIGHT' using errcode = 'P0001';
  end if;
  if jsonb_typeof(p_crew) is distinct from 'array' then raise exception 'BAD_CREW' using errcode = 'P0001'; end if;
  if (select count(*) from jsonb_array_elements(p_crew) x where coalesce((x ->> 'is_purser')::boolean, false)) > 1 then
    raise exception 'ONE_PURSER' using errcode = 'P0001';
  end if;
  if (select count(distinct x ->> 'user_id') from jsonb_array_elements(p_crew) x) <> jsonb_array_length(p_crew) then
    raise exception 'ALREADY_ASSIGNED' using errcode = 'P0001';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object('crew', p.crew_id, 'purser', a.is_purser, 'from', a.zone_from, 'to', a.zone_to) order by p.crew_id), '[]')
    into v_before
    from public.crew_assignments a join public.crew_profiles p on p.user_id = a.user_id where a.flight_uid = p_flight_uid;

  perform set_config('cabin.crew_bulk', '1', true); -- 줄마다 변경 기록을 남기지 않고 아래에서 한 줄로
  delete from public.crew_assignments
   where flight_uid = p_flight_uid
     and user_id::text not in (select x ->> 'user_id' from jsonb_array_elements(p_crew) x);
  -- 남는 배치의 구역·사무장을 먼저 비운다 → 최종 구역끼리만 겹침 검사
  update public.crew_assignments set zone_from = null, zone_to = null, is_purser = false
   where flight_uid = p_flight_uid and (zone_from is not null or is_purser);
  for e in select * from jsonb_array_elements(p_crew) loop
    v_uid := (e ->> 'user_id')::uuid;
    v_from := (e ->> 'zone_from')::int;
    v_to := (e ->> 'zone_to')::int;
    update public.crew_assignments set zone_from = v_from, zone_to = v_to, is_purser = coalesce((e ->> 'is_purser')::boolean, false)
     where flight_uid = p_flight_uid and user_id = v_uid;
    if not found then
      insert into public.crew_assignments (flight_uid, user_id, is_purser, zone_from, zone_to)
      values (p_flight_uid, v_uid, coalesce((e ->> 'is_purser')::boolean, false), v_from, v_to);
    end if;
    v_n := v_n + 1;
  end loop;
  perform set_config('cabin.crew_bulk', '', true);

  select coalesce(jsonb_agg(jsonb_build_object('crew', p.crew_id, 'purser', a.is_purser, 'from', a.zone_from, 'to', a.zone_to) order by p.crew_id), '[]')
    into v_after
    from public.crew_assignments a join public.crew_profiles p on p.user_id = a.user_id where a.flight_uid = p_flight_uid;
  if v_before is distinct from v_after then
    insert into public.audit_log (actor, actor_label, action, target, detail)
    values (auth.uid(), public.actor_label(), 'crew_assignments.save', p_flight_uid,
            jsonb_build_object('before', v_before, 'after', v_after));
  end if;
  return v_n;
end $$;
revoke all on function public.admin_save_flight_crew(text, jsonb) from public, anon;
grant execute on function public.admin_save_flight_crew(text, jsonb) to authenticated;

-- 변경 기록: 편성 한 번에 저장할 때는 줄별로 남기지 않음, 노선 대상은 편명(열쇠가 id로 바뀌어도)
create or replace function public.audit_row()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_old jsonb; v_new jsonb; v_diff jsonb; v_action text; v_target text;
begin
  -- 정기 스케줄로 한꺼번에 만들 때는 줄마다 남기지 않고 함수가 한 줄로 남긴다
  if tg_op = 'INSERT' and coalesce(current_setting('cabin.bulk', true), '') = '1' then
    return new;
  end if;
  -- 승무원 편성을 한 번에 저장할 때도 함수(admin_save_flight_crew)가 한 줄로 남긴다
  if tg_table_name = 'crew_assignments' and coalesce(current_setting('cabin.crew_bulk', true), '') = '1' then
    return coalesce(new, old);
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
  if tg_table_name = 'crew_assignments' then
    v_target := coalesce(v_new ->> 'flight_uid', v_old ->> 'flight_uid') || ' · ' ||
                coalesce((select crew_id from public.crew_profiles
                           where user_id = coalesce(v_new ->> 'user_id', v_old ->> 'user_id')::uuid), '?');
  elsif tg_table_name = 'crew_profiles' then
    v_target := coalesce(v_new ->> 'crew_id', v_old ->> 'crew_id');
  elsif tg_table_name = 'routes' then
    v_target := coalesce(v_new ->> 'flight_no', v_old ->> 'flight_no');
  elsif tg_table_name = 'catalog_status' then
    v_target := coalesce(nullif(coalesce(v_new ->> 'category', v_old ->> 'category'), ''), 'meal') || ' ' || coalesce(v_new ->> 'name', v_old ->> 'name');
  else
    v_target := coalesce(v_new ->> 'id', v_old ->> 'id', v_new ->> 'flight_no', v_old ->> 'flight_no',
                         v_new ->> 'tail_no', v_old ->> 'tail_no', v_new ->> 'code', v_old ->> 'code');
  end if;
  insert into public.audit_log (actor, actor_label, action, target, detail)
  values (auth.uid(), public.actor_label(), v_action, v_target, v_diff);
  return coalesce(new, old);
end $$;

-- 3) 편명 규칙 ----------------------------------------------------------------
create or replace function public.valid_flight_no(p text)
returns boolean language sql immutable as $$ select p ~ '^[A-Z0-9]{2}[0-9]{1,4}[A-Z]?$' $$;

alter table public.flights drop constraint if exists flights_flight_no_check;
alter table public.flights add constraint flights_flight_no_check check (public.valid_flight_no(flight_no));

-- 4) 정기 스케줄 기간(시즌) -------------------------------------------------------
-- 지금까지는 편명이 노선 표의 열쇠(한 편명 = 한 스케줄). 이제 열쇠는 id, 같은 편명은 기간이 겹치지 않는 여러 줄
alter table public.routes add column if not exists id uuid not null default gen_random_uuid();
do $$
begin
  if exists (select 1 from pg_constraint c join pg_attribute a on a.attrelid = c.conrelid and a.attnum = any (c.conkey)
              where c.conrelid = 'public.routes'::regclass and c.contype = 'p' and a.attname = 'flight_no') then
    alter table public.routes drop constraint routes_pkey;
    alter table public.routes add constraint routes_pkey primary key (id);
  end if;
end $$;
alter table public.routes drop constraint if exists routes_flight_no_check;
alter table public.routes add constraint routes_flight_no_check check (public.valid_flight_no(flight_no));
create index if not exists routes_flight_no_idx on public.routes (flight_no, valid_from);

create or replace function public.routes_check_period()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_other public.routes;
begin
  select * into v_other from public.routes
   where flight_no = new.flight_no and id <> new.id
     and valid_from <= new.valid_to and new.valid_from <= valid_to
   limit 1;
  if found then
    raise exception 'ROUTE_PERIOD_OVERLAP:%', new.flight_no || ' ' || to_char(v_other.valid_from, 'MM/DD') || '~' || to_char(v_other.valid_to, 'MM/DD')
      using errcode = 'P0001';
  end if;
  return new;
end $$;
drop trigger if exists routes_check_period on public.routes;
create trigger routes_check_period before insert or update on public.routes
  for each row execute function public.routes_check_period();

-- 임시편: 같은 규칙으로 편명 확인
create or replace function public.admin_create_flight(
  p_flight_no text, p_date date, p_origin text, p_destination text,
  p_dep_local time, p_duration_min int, p_tail text, p_price int)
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
