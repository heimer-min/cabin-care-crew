-- CABIN CARE v3.2 · 승무원 명단 (승무원 로그인)
-- Supabase 대시보드 → SQL Editor → New query 에 전체를 붙여넣고 Run.
-- 기존 데이터는 지우지 않습니다. 여러 번 실행해도 안전합니다.
-- 먼저 프로젝트 폴더에서 `dart run tool/create_crew_accounts.dart`로 crew01~crew05 계정을 만든 뒤 실행하세요.
--
-- 바뀌는 것
--   crew_profiles: 승무원 계정 명단. 여기에 있는 계정만 승무원 앱에 로그인할 수 있다
--                  (고객 앱으로 가입한 계정은 명단에 없으므로 '승무원 계정이 아닙니다')
--   처음 이름은 임시. 바꾸려면 Table Editor → crew_profiles → display_name 수정

create table if not exists public.crew_profiles (
  user_id      uuid primary key references auth.users(id) on delete cascade,
  crew_id      text not null unique check (crew_id ~ '^[a-z0-9_-]{2,20}$'),   -- 로그인 아이디 (crew01)
  display_name text not null check (char_length(display_name) between 1 and 30),  -- 담당자로 표시되는 이름
  created_at   timestamptz not null default now()
);

alter table public.crew_profiles enable row level security;
drop policy if exists "own select" on public.crew_profiles;
create policy "own select" on public.crew_profiles for select to authenticated using (user_id = auth.uid());
revoke all on public.crew_profiles from anon, authenticated;
grant select on public.crew_profiles to authenticated;   -- 명단 추가·이름 변경은 대시보드에서만

-- 시연 계정 5개를 명단에 넣기 (계정이 있을 때만, 이미 있으면 그대로)
insert into public.crew_profiles (user_id, crew_id, display_name)
select u.id, n.crew_id, n.display_name
from auth.users u
join (values ('crew01', '김하늘'), ('crew02', '이구름'), ('crew03', '박바다'), ('crew04', '최별'), ('crew05', '정노을'))
  as n(crew_id, display_name) on u.email = n.crew_id || '@crew.cabincare.test'
on conflict (user_id) do nothing;

-- 확인: 명단
select crew_id, display_name, created_at from public.crew_profiles order by crew_id;
