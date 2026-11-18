-- CABIN CARE v3.3 · 앱 설정 표 (AI 서버 주소)
-- Supabase 대시보드 → SQL Editor → New query 에 전체를 붙여넣고 Run. 여러 번 실행해도 안전합니다.
--
-- app_config: 앱이 실행 중에 읽는 설정. 지금은 ai_url(젯슨 AI 서버의 바깥 주소) 하나.
--   → 터널 주소가 바뀌어도 앱을 다시 빌드하지 않고 이 값만 바꾸면 된다.
-- 읽기: 누구나 / 바꾸기: 승무원 계정만, set_app_config 함수로 정해진 키만 (secret 키 없이 스크립트가 갱신)

create table if not exists public.app_config (
  key        text primary key check (key ~ '^[a-z_]{2,40}$'),
  value      text not null check (char_length(value) <= 500),
  updated_at timestamptz not null default now()
);

alter table public.app_config enable row level security;
drop policy if exists "public read" on public.app_config;
create policy "public read" on public.app_config for select to anon, authenticated using (true);
revoke all on public.app_config from anon, authenticated;
grant select on public.app_config to anon, authenticated;   -- 쓰기는 아래 함수로만

create or replace function public.set_app_config(p_key text, p_value text)
returns public.app_config language plpgsql security definer set search_path = public as $$
declare v_row public.app_config;
begin
  if not exists (select 1 from public.crew_profiles where user_id = auth.uid()) then
    raise exception 'CREW_ONLY' using errcode = 'P0001';
  end if;
  if p_key not in ('ai_url') then
    raise exception 'BAD_KEY' using errcode = 'P0001';
  end if;
  -- ai_url은 https 주소만 (빈 값 = AI 끄기)
  if p_key = 'ai_url' and p_value <> '' and p_value !~ '^https://[A-Za-z0-9.-]+(:[0-9]+)?$' then
    raise exception 'BAD_URL' using errcode = 'P0001';
  end if;
  insert into public.app_config (key, value, updated_at) values (p_key, p_value, now())
  on conflict (key) do update set value = excluded.value, updated_at = now()
  returning * into v_row;
  return v_row;
end $$;

revoke execute on function public.set_app_config(text, text) from public, anon;
grant execute on function public.set_app_config(text, text) to authenticated;

-- 처음 값: 비어 있으면 앱은 AI 버튼을 '현재 이용할 수 없습니다'로 보여 준다
insert into public.app_config (key, value) values ('ai_url', '') on conflict (key) do nothing;

select key, value, updated_at from public.app_config;
