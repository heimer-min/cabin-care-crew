-- 시연 DB: Supabase SQL Editor 에서 한 번 실행 (여러 번 실행해도 같음)
-- 승무원이 앱에서 직접 사원증 사진 올리기 · 기본 프로필과 전환 (2026-11-22, 시연 브랜치, UI_SPEC 4.2-1)
--   사진 파일: Storage crew-photos 의 self/<내 user id>.jpg (본인만 올리기·바꾸기·지우기, 승무원은 모두 보기)
--   crew_profiles.photo_default = true 면 사진이 있어도 기본 프로필(실루엣)로 보임
alter table public.crew_profiles add column if not exists photo_default boolean not null default false;

drop policy if exists "crew own photo insert" on storage.objects;
create policy "crew own photo insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'crew-photos' and name = 'self/' || auth.uid()::text || '.jpg'
              and exists (select 1 from public.crew_profiles c where c.user_id = auth.uid()));
drop policy if exists "crew own photo update" on storage.objects;
create policy "crew own photo update" on storage.objects for update to authenticated
  using (bucket_id = 'crew-photos' and name = 'self/' || auth.uid()::text || '.jpg')
  with check (bucket_id = 'crew-photos' and name = 'self/' || auth.uid()::text || '.jpg');
drop policy if exists "crew own photo delete" on storage.objects;
create policy "crew own photo delete" on storage.objects for delete to authenticated
  using (bucket_id = 'crew-photos' and name = 'self/' || auth.uid()::text || '.jpg');

-- p_mode: 'uploaded' = 방금 올린 내 사진을 쓰기 / 'mine' = 내 사진으로 보기 / 'default' = 기본 프로필로 보기
create or replace function public.set_my_photo(p_mode text)
returns public.crew_profiles language plpgsql security definer set search_path = public as $$
declare v_row public.crew_profiles;
begin
  if not exists (select 1 from public.crew_profiles where user_id = auth.uid()) then
    raise exception 'CREW_ONLY' using errcode = 'P0001';
  end if;
  if p_mode = 'uploaded' then
    update public.crew_profiles set photo_path = 'self/' || auth.uid()::text || '.jpg', photo_default = false
     where user_id = auth.uid() returning * into v_row;
  elsif p_mode = 'default' then
    update public.crew_profiles set photo_default = true where user_id = auth.uid() returning * into v_row;
  elsif p_mode = 'mine' then
    if (select photo_path from public.crew_profiles where user_id = auth.uid()) is null then
      raise exception 'NO_PHOTO' using errcode = 'P0001';
    end if;
    update public.crew_profiles set photo_default = false where user_id = auth.uid() returning * into v_row;
  else
    raise exception 'BAD_MODE' using errcode = 'P0001';
  end if;
  return v_row;
end $$;
revoke execute on function public.set_my_photo(text) from public, anon;
grant execute on function public.set_my_photo(text) to authenticated;

-- 팀원 목록(내 비행 일정·배치 현황)도 기본 프로필을 따르게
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
