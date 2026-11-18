-- CABIN CARE v4 2단계 · 승무원 배치와 로그인 시 자동 배정
-- Supabase 대시보드 → SQL Editor → New query 에 전체를 붙여넣고 Run.
-- 먼저 20261119_ops_flights.sql(1단계)이 실행돼 있어야 합니다. 기존 데이터는 지우지 않습니다. 여러 번 실행해도 안전합니다.
--
-- 바뀌는 것
--   crew_profiles    : + rank(사무장 purser / 승무원 crew) · status(근무 active / 휴가 leave / 병가 sick) · qualified_models(자격 기종, 비면 모든 기종)
--                      운영 관리자는 전체 명단을 보고 이름·직급·상태·자격 기종을 바꿀 수 있다
--   crew_assignments : 운항편마다 승무원 배치(사무장 여부, 담당 구역 시작·끝 열). 운영 관리자만 쓰고, 승무원은 자기 배치만 읽음
--                      막는 것(DB): 같은 승무원 시간 겹침 · 같은 편 구역 겹침 · 휴가·병가 중 배치 · 종료·결항편 배치 · 편마다 사무장 한 명
--   함수             : my_assignments()(승무원 앱이 로그인하면 부름) · admin_set_purser · admin_crew_warnings(경고: 연결 45분 미만,
--                      하루 8시간·월 90시간 초과, 자격 없는 기종, 사무장 없음, 휴가 중 배치)
--   기존 함수 수정   : start_flight · end_flight — 사무장이 배치된 편은 그 사무장(또는 운영 관리자)만 시작·종료 (로그인 없는 구성은 지금처럼)
--   변경 기록        : 배치·명단 변경도 audit_log 에
--
-- 앱 영향: 지금 설치된 승무원 앱(직접 입력)도 그대로 동작한다. 단, 운영 페이지에서 사무장을 배치한 편을
--          로그인한 다른 승무원 계정으로 시작하려 하면 거절된다(PURSER_ONLY).

-- 1) 승무원 명단: 직급·상태·자격 기종 ------------------------------------------
alter table public.crew_profiles add column if not exists rank text not null default 'crew';
alter table public.crew_profiles add column if not exists status text not null default 'active';
alter table public.crew_profiles add column if not exists qualified_models text[] not null default '{}';
alter table public.crew_profiles drop constraint if exists crew_profiles_rank_check;
alter table public.crew_profiles add constraint crew_profiles_rank_check check (rank in ('purser', 'crew'));
alter table public.crew_profiles drop constraint if exists crew_profiles_status_check;
alter table public.crew_profiles add constraint crew_profiles_status_check check (status in ('active', 'leave', 'sick'));
-- 시연: crew01 은 사무장
update public.crew_profiles set rank = 'purser' where crew_id = 'crew01' and rank = 'crew';

drop policy if exists "admin select" on public.crew_profiles;
create policy "admin select" on public.crew_profiles for select to authenticated using (public.is_admin());
drop policy if exists "admin update" on public.crew_profiles;
create policy "admin update" on public.crew_profiles for update to authenticated using (public.is_admin()) with check (public.is_admin());
grant update (display_name, rank, status, qualified_models) on public.crew_profiles to authenticated;

-- 2) 배치 -------------------------------------------------------------------
create table if not exists public.crew_assignments (
  id         uuid primary key default gen_random_uuid(),
  flight_uid text not null references public.flights(id) on delete cascade,
  user_id    uuid not null references public.crew_profiles(user_id) on delete cascade,
  is_purser  boolean not null default false,
  zone_from  int,            -- 담당 구역 시작 열 (둘 다 비면 전체 좌석)
  zone_to    int,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (flight_uid, user_id)
);
create unique index if not exists crew_assignments_one_purser on public.crew_assignments (flight_uid) where is_purser;
create index if not exists crew_assignments_user_idx on public.crew_assignments (user_id);

create or replace function public.crew_assignments_check()
returns trigger language plpgsql security definer set search_path = public as $$
declare f public.flights; c public.crew_profiles; v_other text;
begin
  if (new.zone_from is null) <> (new.zone_to is null)
     or (new.zone_from is not null and (new.zone_from not between 1 and 99 or new.zone_to not between 1 and 99 or new.zone_from > new.zone_to)) then
    raise exception 'BAD_ZONE' using errcode = 'P0001';
  end if;
  select * into f from public.flights where id = new.flight_uid;
  if not found or f.status not in ('scheduled', 'active') then
    raise exception 'NOT_ASSIGNABLE' using errcode = 'P0001';
  end if;
  select * into c from public.crew_profiles where user_id = new.user_id;
  if tg_op = 'INSERT' and c.status <> 'active' then
    raise exception 'CREW_UNAVAILABLE' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.crew_assignments where flight_uid = new.flight_uid and user_id = new.user_id and id <> new.id) then
    raise exception 'ALREADY_ASSIGNED' using errcode = 'P0001';
  end if;
  -- 같은 승무원이 겹치는 시간에 다른 편 (예정·운항 중)
  if f.dep_time is not null and f.arr_time is not null then
    select a.flight_uid into v_other
      from public.crew_assignments a join public.flights g on g.id = a.flight_uid
     where a.user_id = new.user_id and a.id <> new.id and g.status in ('scheduled', 'active')
       and g.dep_time < f.arr_time and g.arr_time > f.dep_time
     limit 1;
    if v_other is not null then raise exception 'CREW_OVERLAP:%', v_other using errcode = 'P0001'; end if;
  end if;
  -- 같은 편에서 구역 겹침 (구역이 없는 승무원 = 전체 좌석은 검사하지 않음)
  if new.zone_from is not null then
    select p.crew_id into v_other
      from public.crew_assignments a join public.crew_profiles p on p.user_id = a.user_id
     where a.flight_uid = new.flight_uid and a.id <> new.id and a.zone_from is not null
       and a.zone_from <= new.zone_to and new.zone_from <= a.zone_to
     limit 1;
    if v_other is not null then raise exception 'ZONE_OVERLAP:%', v_other using errcode = 'P0001'; end if;
  end if;
  new.updated_at := now();
  return new;
end $$;
drop trigger if exists crew_assignments_check on public.crew_assignments;
create trigger crew_assignments_check before insert or update on public.crew_assignments
  for each row execute function public.crew_assignments_check();

alter table public.crew_assignments enable row level security;
drop policy if exists "admin all" on public.crew_assignments;
create policy "admin all" on public.crew_assignments for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists "own select" on public.crew_assignments;
create policy "own select" on public.crew_assignments for select to authenticated using (user_id = auth.uid());
revoke all on public.crew_assignments from anon, authenticated;
grant select, insert, delete on public.crew_assignments to authenticated;
grant update (is_purser, zone_from, zone_to) on public.crew_assignments to authenticated;

-- 사무장 정하기: 같은 편의 다른 사무장은 해제하고 이 승무원을 사무장으로 (한 번에)
create or replace function public.admin_set_purser(p_flight_uid text, p_user_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  update public.crew_assignments set is_purser = false where flight_uid = p_flight_uid and is_purser and user_id <> p_user_id;
  update public.crew_assignments set is_purser = true where flight_uid = p_flight_uid and user_id = p_user_id;
  if not found then raise exception 'NO_ASSIGNMENT' using errcode = 'P0001'; end if;
end $$;

-- 3) 승무원 앱: 내 배치 (어제 ~ 7일 뒤, 한국 날짜 기준) -----------------------------
create or replace function public.my_assignments()
returns table (
  assignment_id uuid, flight_uid text, flight_no text, flight_date date, tail_no text, status text,
  origin text, destination text, dep_time timestamptz, arr_time timestamptz,
  is_purser boolean, zone_from int, zone_to int, purser_name text, purser_crew_id text)
language sql stable security definer set search_path = public as $$
  select a.id, f.id, f.flight_no, f.flight_date, f.tail_no, f.status,
         f.origin, f.destination, f.dep_time, f.arr_time,
         a.is_purser, a.zone_from, a.zone_to, p.display_name, p.crew_id
    from public.crew_assignments a
    join public.flights f on f.id = a.flight_uid
    left join public.crew_assignments pa on pa.flight_uid = a.flight_uid and pa.is_purser
    left join public.crew_profiles p on p.user_id = pa.user_id
   where a.user_id = auth.uid()
     and f.flight_date between (now() at time zone 'Asia/Seoul')::date - 1 and (now() at time zone 'Asia/Seoul')::date + 7
   order by f.dep_time nulls last, f.id
$$;
revoke execute on function public.my_assignments() from public, anon;
grant execute on function public.my_assignments() to authenticated;

-- 4) 경고 (막지 않고 알려 주기) ------------------------------------------------------
create or replace function public.admin_crew_warnings(p_from date, p_to date)
returns table (kind text, crew_id text, display_name text, flight_uid text, detail text)
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  return query
  with af as (   -- 기간 앞뒤 하루를 더해 연결 시간도 볼 수 있게
    select a.user_id, p.crew_id, p.display_name, p.status as crew_status, p.qualified_models,
           f.id as fid, f.flight_no, f.flight_date, f.dep_time, f.arr_time, f.status, ac.model
      from public.crew_assignments a
      join public.crew_profiles p on p.user_id = a.user_id
      join public.flights f on f.id = a.flight_uid
      left join public.aircraft ac on ac.tail_no = f.tail_no
     where f.status <> 'cancelled' and f.flight_date between p_from - 1 and p_to + 1
  ), seq as (
    select af.*, lag(af.arr_time) over (partition by af.user_id order by af.dep_time) as prev_arr,
           lag(af.flight_no) over (partition by af.user_id order by af.dep_time) as prev_no
      from af where af.dep_time is not null
  )
  -- 앞 편과 연결 45분 미만
  select 'connection'::text, s.crew_id, s.display_name, s.fid,
         format('%s 다음 연결 %s분 (45분 미만)', s.prev_no, (extract(epoch from s.dep_time - s.prev_arr) / 60)::int)
    from seq s
   where s.prev_arr is not null and s.dep_time - s.prev_arr < interval '45 minutes'
     and s.flight_date between p_from and p_to
  union all
  -- 하루(한국 날짜) 비행 8시간 초과
  select 'daily', d.crew_id, d.display_name, null,
         format('%s 비행 %s시간 %s분 (8시간 초과)', to_char(d.day, 'MM/DD'), d.mins / 60, d.mins % 60)
    from (select af.crew_id, af.display_name, (af.dep_time at time zone 'Asia/Seoul')::date as day,
                 (sum(extract(epoch from af.arr_time - af.dep_time)) / 60)::int as mins
            from af where af.dep_time is not null and af.arr_time is not null
           group by 1, 2, 3) d
   where d.mins > 480 and d.day between p_from and p_to
  union all
  -- 월 비행 90시간 초과 (기간에 걸친 달 전체)
  select 'monthly', m.crew_id, m.display_name, null,
         format('%s월 비행 %s시간 (90시간 초과)', extract(month from m.mon)::int, m.mins / 60)
    from (select p.crew_id, p.display_name, date_trunc('month', f.flight_date)::date as mon,
                 (sum(extract(epoch from f.arr_time - f.dep_time)) / 60)::int as mins
            from public.crew_assignments a
            join public.crew_profiles p on p.user_id = a.user_id
            join public.flights f on f.id = a.flight_uid
           where f.status <> 'cancelled' and f.dep_time is not null and f.arr_time is not null
             and f.flight_date between date_trunc('month', p_from)::date and (date_trunc('month', p_to) + interval '1 month - 1 day')::date
           group by 1, 2, 3) m
   where m.mins > 5400
  union all
  -- 자격 없는 기종
  select 'qualification', af.crew_id, af.display_name, af.fid, format('자격 없는 기종 %s', af.model)
    from af
   where af.model is not null and cardinality(af.qualified_models) > 0 and not (af.model = any (af.qualified_models))
     and af.flight_date between p_from and p_to and af.status in ('scheduled', 'active')
  union all
  -- 휴가·병가 중인데 예정된 배치가 남음
  select 'leave', af.crew_id, af.display_name, af.fid,
         case af.crew_status when 'leave' then '휴가 중 배치' else '병가 중 배치' end
    from af
   where af.crew_status <> 'active' and af.status = 'scheduled' and af.flight_date between p_from and p_to
  union all
  -- 배치는 있는데 사무장이 없음
  select 'no_purser', null, null, f.id, '사무장 없음'
    from public.flights f
   where f.status in ('scheduled', 'active') and f.flight_date between p_from and p_to
     and exists (select 1 from public.crew_assignments a where a.flight_uid = f.id)
     and not exists (select 1 from public.crew_assignments a where a.flight_uid = f.id and a.is_purser);
end $$;

revoke execute on function public.crew_assignments_check() from public, anon, authenticated;
revoke execute on function public.admin_set_purser(text, uuid) from public, anon;
revoke execute on function public.admin_crew_warnings(date, date) from public, anon;
grant execute on function public.admin_set_purser(text, uuid) to authenticated;
grant execute on function public.admin_crew_warnings(date, date) to authenticated;

-- 5) 비행 시작·종료: 사무장이 배치된 편은 그 사무장 또는 운영 관리자만 ---------------
--    로그인하지 않은 구성(기본·A·B)과 사무장이 없는 편은 지금처럼 누구나
create or replace function public.ops_check_purser(p_flight_uid text)
returns void language plpgsql stable security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null or public.is_admin() then return; end if;
  if not exists (select 1 from public.crew_profiles where user_id = v_uid) then return; end if;
  if exists (select 1 from public.crew_assignments where flight_uid = p_flight_uid and is_purser)
     and not exists (select 1 from public.crew_assignments where flight_uid = p_flight_uid and is_purser and user_id = v_uid) then
    raise exception 'PURSER_ONLY' using errcode = 'P0001';
  end if;
end $$;
revoke execute on function public.ops_check_purser(text) from public, anon, authenticated;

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
  perform public.ops_check_purser(v_id);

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

create or replace function public.end_flight(p_id text)
returns public.flights language plpgsql security definer set search_path = public as $$
declare v_row public.flights;
begin
  perform public.ops_check_purser(p_id);
  update public.flights set status = 'closed', ended_at = now()
   where id = p_id and status = 'active'
  returning * into v_row;
  if not found then
    select * into v_row from public.flights where id = p_id;
  end if;
  return v_row;
end $$;

-- 6) 변경 기록: 배치·명단도 (대상 이름을 알아보기 쉽게) ------------------------------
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
  if tg_table_name = 'crew_assignments' then
    v_target := coalesce(v_new ->> 'flight_uid', v_old ->> 'flight_uid') || ' · ' ||
                coalesce((select crew_id from public.crew_profiles
                           where user_id = coalesce(v_new ->> 'user_id', v_old ->> 'user_id')::uuid), '?');
  elsif tg_table_name = 'crew_profiles' then
    v_target := coalesce(v_new ->> 'crew_id', v_old ->> 'crew_id');
  else
    v_target := coalesce(v_new ->> 'id', v_old ->> 'id', v_new ->> 'flight_no', v_old ->> 'flight_no',
                         v_new ->> 'tail_no', v_old ->> 'tail_no', v_new ->> 'code', v_old ->> 'code');
  end if;
  insert into public.audit_log (actor, actor_label, action, target, detail)
  values (auth.uid(), public.actor_label(), v_action, v_target, v_diff);
  return coalesce(new, old);
end $$;

drop trigger if exists audit_crew_assignments on public.crew_assignments;
create trigger audit_crew_assignments after insert or update or delete on public.crew_assignments
  for each row execute function public.audit_row();
drop trigger if exists audit_crew_profiles on public.crew_profiles;
create trigger audit_crew_profiles after update on public.crew_profiles
  for each row execute function public.audit_row();

-- 확인
select crew_id, display_name, rank, status from public.crew_profiles order by crew_id;
