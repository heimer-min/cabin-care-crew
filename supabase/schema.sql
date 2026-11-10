-- CABIN CARE · Supabase 스키마
-- Supabase 대시보드 → SQL Editor → New query 에 전체를 붙여넣고 Run 하세요.
-- (여러 번 실행해도 안전하도록 작성되어 있습니다.)

create extension if not exists pgcrypto;

-- 1) 요청 테이블 ---------------------------------------------------------
create table if not exists public.requests (
  id             uuid primary key default gen_random_uuid(),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  flight         text not null default 'DEMO' check (char_length(flight) between 1 and 10),
  seat           text not null check (seat ~ '^[1-9][0-9]{0,2}[A-Z]$'),
  category       text not null check (category in ('drink','comfort','meal','duty','other')),
  category_label text not null check (char_length(category_label) <= 30),
  item           text not null check (char_length(item) <= 40),
  meal           text check (meal is null or char_length(meal) <= 60),
  quantity       int  not null default 1 check (quantity between 1 and 10),
  note           text check (note is null or char_length(note) <= 300),
  -- pending: 접수됨 / in_progress: 처리 중 / done: 완료
  status         text not null default 'pending' check (status in ('pending','in_progress','done')),
  handled_by     text check (handled_by is null or char_length(handled_by) <= 30)
);

create index if not exists requests_flight_created_idx
  on public.requests (flight, created_at desc);

-- 2) updated_at 자동 갱신 ------------------------------------------------
create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

drop trigger if exists requests_touch on public.requests;
create trigger requests_touch before update on public.requests
  for each row execute function public.touch_updated_at();

-- 3) 접근 권한 (RLS) -----------------------------------------------------
-- ⚠️ 과제 시연용 설정입니다. 로그인 없이 누구나 요청 등록/조회/상태 변경이 가능합니다.
--    실제 서비스라면 승무원 로그인(Auth) 후에만 조회·수정되도록 바꿔야 합니다.
alter table public.requests enable row level security;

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

-- 테이블 사용 권한을 명시적으로 부여 ("Automatically expose new tables" 설정과 무관하게 동작)
grant usage on schema public to anon, authenticated;
grant select, insert, delete on public.requests to anon, authenticated;

-- 승객 화면에서는 상태/담당자 외 컬럼을 바꿀 수 없도록 컬럼 단위로 제한
revoke update on public.requests from anon, authenticated;
grant  update (status, handled_by) on public.requests to anon, authenticated;

-- 4) 실시간(Realtime) 활성화 --------------------------------------------
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'requests'
  ) then
    alter publication supabase_realtime add table public.requests;
  end if;
end $$;
