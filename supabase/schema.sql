-- CABIN CARE · Supabase 스키마 (v2.0 — 운항편·기체 번호 구조)
-- 새 프로젝트: Supabase 대시보드 → SQL Editor → New query 에 전체를 붙여넣고 Run.
-- (여러 번 실행해도 안전하도록 작성되어 있습니다.)
-- 이미 쓰던 프로젝트의 구조를 바꿀 때: 기존 데이터가 필요 없으면 reset.sql → 이 파일 순서로 실행.
--   (이 파일은 '없으면 만든다' 방식이라, 이미 있는 테이블에 바뀐 칸을 더해 주지는 않는다)
--
-- 개념
--   편명(flight_no, 예: KE901): 매일 같은 번호로 운항하는 '노선'
--   기체 번호(tail_no, 예: HL8250): 실제 비행기. 좌석 QR에는 이 값과 좌석만 넣는다 (?tail=HL8250&seat=45A)
--   운항편(flights.id, 예: KE901-20261112): 편명 + 출발일. 승무원 앱의 '비행 시작'으로 기체에 연결
--   승객 요청은 tail_no 만 보내고, 서버 트리거가 그 기체에서 운항 중인 운항편을 붙인다

create extension if not exists pgcrypto;

-- 1) 기체 ----------------------------------------------------------------
create table if not exists public.aircraft (
  tail_no    text primary key check (tail_no ~ '^[A-Z0-9-]{2,10}$'),
  model      text check (model is null or char_length(model) <= 30),
  created_at timestamptz not null default now()
);

-- 2) 운항편 --------------------------------------------------------------
create table if not exists public.flights (
  id          text primary key,                       -- 'KE901-20261112'
  flight_no   text not null check (flight_no ~ '^[A-Z0-9]{2,10}$'),
  flight_date date not null,
  tail_no     text not null references public.aircraft(tail_no),
  status      text not null default 'active' check (status in ('active', 'closed')),
  started_at  timestamptz not null default now(),
  ended_at    timestamptz,
  check (id = flight_no || '-' || to_char(flight_date, 'YYYYMMDD'))
);
-- 기체 하나에 운항 중인 비행은 하나만
create unique index if not exists flights_one_active_per_tail
  on public.flights (tail_no) where status = 'active';

-- 3) 요청 ----------------------------------------------------------------
create table if not exists public.requests (
  id             uuid primary key default gen_random_uuid(),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  flight_uid     text not null references public.flights(id),   -- 운항편 (트리거가 채움)
  tail_no        text not null,                                  -- 기체 번호 (QR 값)
  flight         text not null check (char_length(flight) between 1 and 10),  -- 편명 (트리거가 채움, 표시용)
  seat           text not null check (seat ~ '^[1-9][0-9]{0,2}[A-Z]$'),
  category       text not null check (category in ('drink','comfort','meal','duty','other')),
  category_label text not null check (char_length(category_label) <= 30),
  item           text not null check (char_length(item) <= 40),
  meal           text check (meal is null or char_length(meal) <= 60),
  quantity       int  not null default 1 check (quantity between 1 and 10),
  note           text check (note is null or char_length(note) <= 300),
  -- pending: 접수됨 / in_progress: 준비 중 / done: 완료
  status         text not null default 'pending' check (status in ('pending','in_progress','done')),
  handled_by     text check (handled_by is null or char_length(handled_by) <= 30)
);
create index if not exists requests_flight_uid_idx on public.requests (flight_uid, created_at desc);

-- 4) 트리거 ---------------------------------------------------------------
-- updated_at 자동 갱신
create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

drop trigger if exists requests_touch on public.requests;
create trigger requests_touch before update on public.requests
  for each row execute function public.touch_updated_at();

-- 요청이 들어오면 기체의 운항 중인 운항편을 붙임 (기체 번호 없거나 운항 중 비행이 없으면 거절)
create or replace function public.requests_assign_flight()
returns trigger language plpgsql security definer set search_path = public as $$
declare f public.flights;
begin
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

drop trigger if exists requests_assign_flight on public.requests;
create trigger requests_assign_flight before insert on public.requests
  for each row execute function public.requests_assign_flight();

-- 5) 비행 시작 / 종료 (승무원 앱이 호출) -----------------------------------
--    같은 운항편으로 이미 시작돼 있으면 그대로 합류.
--    그 기체에서 다른 운항편이 운항 중이면 TAIL_BUSY:<id> 오류 → p_replace = true 면 그 운항편을 종료하고 시작.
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

  insert into public.aircraft (tail_no) values (p_tail_no) on conflict do nothing;

  select * into v_cur from public.flights where tail_no = p_tail_no and status = 'active';
  if found and v_cur.id <> v_id then
    if not p_replace then
      raise exception 'TAIL_BUSY:%', v_cur.id using errcode = 'P0001';
    end if;
    update public.flights set status = 'closed', ended_at = now() where id = v_cur.id;
  end if;

  -- 같은 운항편이 다른 기체에서 운항 중이었으면(기체 교체) 이 기체로 옮긴다
  insert into public.flights (id, flight_no, flight_date, tail_no, status, started_at)
  values (v_id, p_flight_no, p_flight_date, p_tail_no, 'active', now())
  on conflict (id) do update
    set tail_no = excluded.tail_no, status = 'active', ended_at = null
  returning * into v_row;
  return v_row;
end $$;

create or replace function public.end_flight(p_id text)
returns public.flights language plpgsql security definer set search_path = public as $$
declare v_row public.flights;
begin
  update public.flights set status = 'closed', ended_at = now()
   where id = p_id and status = 'active'
  returning * into v_row;
  if not found then
    select * into v_row from public.flights where id = p_id;
  end if;
  return v_row;
end $$;

-- 6) 접근 권한 (RLS) -------------------------------------------------------
-- ⚠️ 과제 시연용 설정입니다. 로그인 없이 누구나 요청 등록/조회/상태 변경이 가능합니다.
--    실제 서비스라면 승무원 로그인(Auth) 후에만 조회·수정·비행 시작이 되도록 바꿔야 합니다.
alter table public.requests enable row level security;
alter table public.aircraft enable row level security;
alter table public.flights  enable row level security;

drop policy if exists "demo insert" on public.requests;
create policy "demo insert" on public.requests
  for insert to anon, authenticated
  with check (status = 'pending' and handled_by is null);

drop policy if exists "demo select" on public.requests;
create policy "demo select" on public.requests
  for select to anon, authenticated using (true);

drop policy if exists "demo update" on public.requests;
create policy "demo update" on public.requests
  for update to anon, authenticated using (true) with check (true);

drop policy if exists "demo delete" on public.requests;
create policy "demo delete" on public.requests
  for delete to anon, authenticated using (true);

drop policy if exists "demo select" on public.aircraft;
create policy "demo select" on public.aircraft for select to anon, authenticated using (true);
drop policy if exists "demo select" on public.flights;
create policy "demo select" on public.flights for select to anon, authenticated using (true);

-- 테이블 사용 권한을 명시적으로 부여 ("Automatically expose new tables" 설정과 무관하게 동작)
grant usage on schema public to anon, authenticated;
grant select, insert, delete on public.requests to anon, authenticated;
grant select on public.aircraft, public.flights to anon, authenticated;   -- 변경은 아래 함수로만

-- 승객 화면에서는 상태/담당자 외 컬럼을 바꿀 수 없도록 컬럼 단위로 제한
revoke update on public.requests from anon, authenticated;
grant  update (status, handled_by) on public.requests to anon, authenticated;

grant execute on function public.start_flight(text, date, text, boolean) to anon, authenticated;
grant execute on function public.end_flight(text) to anon, authenticated;

-- 7) 실시간(Realtime) 활성화 -----------------------------------------------
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'requests'
  ) then
    alter publication supabase_realtime add table public.requests;
  end if;
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'flights'
  ) then
    alter publication supabase_realtime add table public.flights;
  end if;
end $$;
