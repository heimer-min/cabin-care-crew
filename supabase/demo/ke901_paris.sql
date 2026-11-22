-- CABIN CARE · 실제 시연 구성 — KE901 인천(ICN) → 파리(CDG), B777-300ER (시연 브랜치 전용)
-- ⚠️ 시연용 Supabase 프로젝트에서만 실행한다 (main 포트폴리오 DB에는 실행하지 않음).
--
-- 순서 (새 프로젝트)
--   ① SQL Editor에서 supabase/schema.sql 전체 실행 (RLS 경고창은 "Run and enable RLS")
--   ② Mac 프로젝트 폴더에서  dart run tool/create_demo_crew.dart   (승무원 계정 6개 crew01~crew06)
--   ③ SQL Editor에서 이 파일 전체 실행
-- 여러 번 실행해도 안전하다. 계정을 나중에 만들었으면 이 파일을 다시 실행하면 명단·배치가 채워진다.
-- 화면 기준: docs/UI_SPEC.md 7장

-- 1) 공항·기체·운항편 ------------------------------------------------------------
insert into public.airports (code, tz) values ('ICN', 'Asia/Seoul'), ('CDG', 'Europe/Paris')
on conflict (code) do update set tz = excluded.tz;

insert into public.aircraft (tail_no, model) values ('HL8250', 'B777-300ER')
on conflict (tail_no) do update set model = excluded.model;

-- 11/27(금) 12:05 한국시간 출발 → 같은 날 18:35 파리 현지 도착 (14시간 30분)
insert into public.flights (id, flight_no, flight_date, tail_no, status, started_at,
                            origin, destination, dep_time, arr_time, sched_dep_time, price, business_price)
values ('KE901-20261127', 'KE901', date '2026-11-27', 'HL8250', 'scheduled', now(),
        'ICN', 'CDG', timestamptz '2026-11-27 12:05+09', timestamptz '2026-11-27 18:35+01',
        timestamptz '2026-11-27 12:05+09', 1500000, 4500000)
on conflict (id) do update
  set tail_no = excluded.tail_no, origin = excluded.origin, destination = excluded.destination,
      dep_time = excluded.dep_time, arr_time = excluded.arr_time, sched_dep_time = excluded.sched_dep_time;

-- 2) 듀티 코드 · 좌석 문자 구역 ---------------------------------------------------------
--    구역 = 열 범위(zone_from–zone_to) + 좌석 문자(zone_seats, 비면 그 열 전체)
alter table public.crew_assignments add column if not exists duty_code text;
alter table public.crew_assignments add column if not exists zone_seats text;
alter table public.crew_assignments drop constraint if exists crew_assignments_duty_code_check;
alter table public.crew_assignments add constraint crew_assignments_duty_code_check
  check (duty_code is null or duty_code ~ '^[A-Z0-9]{1,8}$');
alter table public.crew_assignments drop constraint if exists crew_assignments_zone_seats_check;
alter table public.crew_assignments add constraint crew_assignments_zone_seats_check
  check (zone_seats is null or zone_seats ~ '^[A-Z]{1,10}$');
grant update (duty_code, zone_seats) on public.crew_assignments to authenticated;

-- 구역 겹침: 열이 겹치고, 좌석 문자도 겹칠 때만 (문자가 빈 구역은 그 열 전체)
create or replace function public.seat_letters_overlap(a text, b text)
returns boolean language sql immutable as $$
  select a is null or b is null
      or exists (select 1 from regexp_split_to_table(a, '') l where strpos(b, l) > 0)
$$;

create or replace function public.crew_assignments_check()
returns trigger language plpgsql security definer set search_path = public as $$
declare f public.flights; c public.crew_profiles; v_other text;
begin
  if (new.zone_from is null) <> (new.zone_to is null)
     or (new.zone_from is not null and (new.zone_from not between 1 and 99 or new.zone_to not between 1 and 99 or new.zone_from > new.zone_to))
     or (new.zone_seats is not null and new.zone_from is null) then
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
  if f.dep_time is not null and f.arr_time is not null then
    select a.flight_uid into v_other
      from public.crew_assignments a join public.flights g on g.id = a.flight_uid
     where a.user_id = new.user_id and a.id <> new.id and g.status in ('scheduled', 'active')
       and g.dep_time < f.arr_time and g.arr_time > f.dep_time
     limit 1;
    if v_other is not null then raise exception 'CREW_OVERLAP:%', v_other using errcode = 'P0001'; end if;
  end if;
  if new.zone_from is not null then
    select p.crew_id into v_other
      from public.crew_assignments a join public.crew_profiles p on p.user_id = a.user_id
     where a.flight_uid = new.flight_uid and a.id <> new.id and a.zone_from is not null
       and a.zone_from <= new.zone_to and new.zone_from <= a.zone_to
       and public.seat_letters_overlap(a.zone_seats, new.zone_seats)
     limit 1;
    if v_other is not null then raise exception 'ZONE_OVERLAP:%', v_other using errcode = 'P0001'; end if;
  end if;
  new.updated_at := now();
  return new;
end $$;
revoke execute on function public.crew_assignments_check() from public, anon, authenticated;

-- 부사무장(AP) 직급 — 사원증에 '부사무장'으로
alter table public.crew_profiles drop constraint if exists crew_profiles_rank_check;
alter table public.crew_profiles add constraint crew_profiles_rank_check check (rank in ('purser', 'ap', 'crew'));

-- 3) 승무원 앱: 내 배치 (날짜 제한 없음 — 리허설 날짜와 상관없이 KE901-20261127 연결) + 듀티·좌석 문자 -----
drop function if exists public.my_assignments();
create or replace function public.my_assignments()
returns table (
  assignment_id uuid, flight_uid text, flight_no text, flight_date date, tail_no text, status text,
  origin text, destination text, dep_time timestamptz, arr_time timestamptz,
  is_purser boolean, zone_from int, zone_to int, purser_name text, purser_crew_id text,
  duty_code text, zone_seats text)
language sql stable security definer set search_path = public as $$
  select a.id, f.id, f.flight_no, f.flight_date, f.tail_no, f.status,
         f.origin, f.destination, f.dep_time, f.arr_time,
         a.is_purser, a.zone_from, a.zone_to, p.display_name, p.crew_id,
         a.duty_code, a.zone_seats
    from public.crew_assignments a
    join public.flights f on f.id = a.flight_uid
    left join public.crew_assignments pa on pa.flight_uid = a.flight_uid and pa.is_purser
    left join public.crew_profiles p on p.user_id = pa.user_id
   where a.user_id = auth.uid()
   order by f.dep_time nulls last, f.id
$$;
revoke execute on function public.my_assignments() from public, anon;
grant execute on function public.my_assignments() to authenticated;

drop function if exists public.flight_crew_roster(text);
create or replace function public.flight_crew_roster(p_flight_uid text)
returns table (user_id uuid, crew_id text, display_name text, is_purser boolean, zone_from int, zone_to int,
               employee_no text, photo_path text, duty_code text, zone_seats text)
language plpgsql stable security definer set search_path = public as $$
begin
  if not (exists (select 1 from public.crew_profiles where crew_profiles.user_id = auth.uid()) or public.is_admin()) then
    raise exception 'CREW_ONLY' using errcode = 'P0001';
  end if;
  return query
    select a.user_id, p.crew_id, p.display_name, a.is_purser, a.zone_from, a.zone_to, p.employee_no,
           case when p.photo_default then null else p.photo_path end,   -- 기본 프로필로 둔 승무원은 사진 없음처럼
           a.duty_code, a.zone_seats
      from public.crew_assignments a join public.crew_profiles p on p.user_id = a.user_id
     where a.flight_uid = p_flight_uid
     order by a.is_purser desc, a.zone_from nulls first, a.zone_seats nulls first, p.crew_id;
end $$;
revoke execute on function public.flight_crew_roster(text) from public, anon;
grant execute on function public.flight_crew_roster(text) to authenticated;

-- 4) 연습 반복: 비행 종료 = 이번 비행의 요청을 지우고 '예정'으로 되돌림 → 다시 비행 시작 가능 -----------
create or replace function public.end_flight(p_id text)
returns public.flights language plpgsql security definer set search_path = public as $$
declare v_row public.flights;
begin
  perform public.ops_check_purser(p_id);
  -- 운항편을 먼저 되돌리고 요청을 지운다 → 앱이 '비행 종료'를 먼저 받아 '승객이 취소' 안내를 띄우지 않음
  update public.flights set status = 'scheduled', ended_at = now()
   where id = p_id and status = 'active'
  returning * into v_row;
  delete from public.requests where flight_uid = p_id;
  if not found then
    select * into v_row from public.flights where id = p_id;
  end if;
  return v_row;
end $$;

-- 5) 시연 좌석 QR 6개의 탑승객 이름 (Table Editor에서 passenger_name 칸을 고치면 QR 웹에 바로 반영) ----------
create table if not exists public.demo_seats (
  seat           text primary key check (public.valid_seat(seat)),
  passenger_name text not null default '' check (char_length(passenger_name) <= 40),
  pnr            text check (pnr is null or pnr ~ '^[A-Z0-9]{6}$'),
  duty_code      text,         -- 참고: 이 좌석을 맡는 듀티 (화면에는 안 씀)
  updated_at     timestamptz not null default now()
);
alter table public.demo_seats enable row level security;
drop policy if exists "public read" on public.demo_seats;
create policy "public read" on public.demo_seats for select to anon, authenticated using (true);
revoke all on public.demo_seats from anon, authenticated;
grant select on public.demo_seats to anon, authenticated;
drop trigger if exists demo_seats_touch on public.demo_seats;
create trigger demo_seats_touch before update on public.demo_seats
  for each row execute function public.touch_updated_at();

insert into public.demo_seats (seat, passenger_name, pnr, duty_code) values
  ('1A',  '이서준',       'KF7Q2M', 'PURSER'),
  ('8J',  'Emma MARTIN',  'KP4X8D', 'AP'),
  ('30C', '박지아',       'KY3N6R', 'YAL'),
  ('35H', '최도윤',       'KY8W1T', 'YAR'),
  ('46B', 'Lucas BERNARD', 'KY5H9C', 'YBL'),
  ('52J', '정하은',       'KY2L7V', 'YBR')
on conflict (seat) do nothing;   -- 이미 고친 이름은 그대로 둔다

-- 6) 승무원 명단 · 배치 (계정이 있을 때만 — ② 스크립트를 먼저) -----------------------------------
insert into public.crew_profiles (user_id, crew_id, display_name, rank, status, qualified_models)
select u.id, v.crew_id, v.name, v.rank, 'active', '{B777-300ER}'
  from (values ('crew01', '김민정', 'purser'), ('crew02', '김민경', 'ap'),
               ('crew03', '윤서영', 'crew'),   ('crew04', '장유리', 'crew'),
               ('crew05', '함지윤', 'crew'),   ('crew06', '전은세', 'crew')) as v(crew_id, name, rank)
  join auth.users u on u.email = v.crew_id || '@crew.cabincare.test'
on conflict (user_id) do update set display_name = excluded.display_name, rank = excluded.rank;

-- (배치 검사 트리거가 insert 때 이미 있는 배치를 막으므로 on conflict 대신: 있으면 고치고, 없으면 넣는다)
drop table if exists pg_temp.demo_crew;
create temp table demo_crew (crew_id text, purser boolean, zf int, zt int, duty text, seats text);
insert into demo_crew values
  ('crew01', true,  1,  2,  'PURSER', null),
  ('crew02', false, 7,  15, 'AP',     null),
  ('crew03', false, 28, 40, 'YAL',    'ABCD'),
  ('crew04', false, 28, 40, 'YAR',    'EFGHJ'),
  ('crew05', false, 41, 53, 'YBL',    'ABCD'),
  ('crew06', false, 41, 53, 'YBR',    'EFGHJ');
-- 구역을 먼저 비워서 고치는 도중 겹침 검사에 걸리지 않게
update public.crew_assignments set zone_from = null, zone_to = null, zone_seats = null, is_purser = false
 where flight_uid = 'KE901-20261127';
update public.crew_assignments a
   set is_purser = v.purser, zone_from = v.zf, zone_to = v.zt, duty_code = v.duty, zone_seats = v.seats
  from demo_crew v join public.crew_profiles p on p.crew_id = v.crew_id
 where a.flight_uid = 'KE901-20261127' and a.user_id = p.user_id;
insert into public.crew_assignments (flight_uid, user_id, is_purser, zone_from, zone_to, duty_code, zone_seats)
select 'KE901-20261127', p.user_id, v.purser, v.zf, v.zt, v.duty, v.seats
  from demo_crew v join public.crew_profiles p on p.crew_id = v.crew_id
 where not exists (select 1 from public.crew_assignments a where a.flight_uid = 'KE901-20261127' and a.user_id = p.user_id);

-- 확인: 6줄이 나오면 완료 (계정이 아직 없으면 0줄 → ② 뒤에 이 파일을 다시 실행)
select a.duty_code, p.display_name, p.crew_id, a.zone_from || '–' || a.zone_to || '열 ' || coalesce(a.zone_seats, '전체') as zone
  from public.crew_assignments a join public.crew_profiles p on p.user_id = a.user_id
 where a.flight_uid = 'KE901-20261127'
 order by a.is_purser desc, a.zone_from, a.zone_seats;
