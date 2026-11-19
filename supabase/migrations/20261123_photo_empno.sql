-- v4.11 승무원 사번·증명사진
-- 20261122_business_staff.sql 다음에 실행. 여러 번 실행해도 됨.
--
-- 1) crew_profiles에 사번(employee_no)·사진 경로(photo_path). 사번은 로그인 아이디와 따로 — 기본 형식 CC-입사연월-번호
-- 2) 승무원을 만들면 사번 자동 부여(트리거), 기존 승무원도 처음 한 번
-- 3) 운영 관리자만 사번 수정(admin_set_employee_no)·사진 지정(admin_set_staff_photo)
-- 4) 직원 목록·편성 명단 결과에 사번·사진
-- 5) 사진 보관함(Storage 버킷 crew-photos, 비공개): 올리기·지우기는 운영 관리자, 보기는 운영 관리자와 승무원

-- 1) 칸 ---------------------------------------------------------------------------------
alter table public.crew_profiles add column if not exists employee_no text;
alter table public.crew_profiles add column if not exists photo_path text;
alter table public.crew_profiles drop constraint if exists crew_profiles_employee_no_check;
alter table public.crew_profiles add constraint crew_profiles_employee_no_check check (employee_no ~ '^[A-Z0-9-]{3,20}$');
create unique index if not exists crew_profiles_employee_no_key on public.crew_profiles (employee_no);

-- 2) 다음 사번: CC-YYMM-NNNN (번호는 CC 형식 사번 중 가장 큰 번호 + 1) --------------------------
create or replace function public.next_employee_no(p_at timestamptz default now())
returns text language sql stable security definer set search_path = public as $$
  select 'CC-' || to_char(coalesce(p_at, now()) at time zone 'Asia/Seoul', 'YYMM') || '-'
         || lpad((coalesce(max((regexp_match(employee_no, '^CC-[0-9]{4}-([0-9]+)$'))[1]::int), 0) + 1)::text, 4, '0')
    from public.crew_profiles
$$;
revoke all on function public.next_employee_no(timestamptz) from public, anon, authenticated;

create or replace function public.crew_profiles_employee_no()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.employee_no is null then new.employee_no := public.next_employee_no(new.created_at); end if;
  return new;
end $$;
drop trigger if exists crew_profiles_employee_no on public.crew_profiles;
create trigger crew_profiles_employee_no before insert on public.crew_profiles
  for each row execute function public.crew_profiles_employee_no();

-- 기존 승무원: 만든 순서대로 한 번 부여
do $$
declare r record;
begin
  for r in select user_id, created_at from public.crew_profiles where employee_no is null order by created_at, crew_id loop
    update public.crew_profiles set employee_no = public.next_employee_no(r.created_at) where user_id = r.user_id;
  end loop;
end $$;

-- 3) 운영 관리자: 사번 수정 · 사진 지정 ------------------------------------------------------
create or replace function public.admin_set_employee_no(p_user_id uuid, p_no text)
returns text language plpgsql security definer set search_path = public as $$
declare v text := upper(btrim(coalesce(p_no, '')));
begin
  perform public.ops_require_admin();
  if not exists (select 1 from public.crew_profiles where user_id = p_user_id) then raise exception 'NOT_STAFF' using errcode = 'P0001'; end if;
  if v !~ '^[A-Z0-9-]{3,20}$' then raise exception 'BAD_EMPLOYEE_NO' using errcode = 'P0001'; end if;
  if exists (select 1 from public.crew_profiles where employee_no = v and user_id <> p_user_id) then
    raise exception 'EMPLOYEE_NO_TAKEN' using errcode = 'P0001';
  end if;
  update public.crew_profiles set employee_no = v where user_id = p_user_id;   -- 변경 기록은 기존 트리거가 남김
  return v;
end $$;

-- 사진: 보관함에 올린 뒤 경로를 지정(null이면 지움). 경로는 '<승무원 계정 id>/파일' 만
create or replace function public.admin_set_staff_photo(p_user_id uuid, p_path text)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  if not exists (select 1 from public.crew_profiles where user_id = p_user_id) then raise exception 'NOT_STAFF' using errcode = 'P0001'; end if;
  if p_path is not null and p_path !~ ('^' || p_user_id::text || '/[A-Za-z0-9._-]{1,80}$') then
    raise exception 'BAD_PHOTO' using errcode = 'P0001';
  end if;
  update public.crew_profiles set photo_path = p_path where user_id = p_user_id;
end $$;
revoke all on function public.admin_set_employee_no(uuid, text) from public, anon;
revoke all on function public.admin_set_staff_photo(uuid, text) from public, anon;
grant execute on function public.admin_set_employee_no(uuid, text) to authenticated;
grant execute on function public.admin_set_staff_photo(uuid, text) to authenticated;

-- 4) 결과에 사번·사진 (반환 모양이 바뀌어 지우고 다시 만듦) ----------------------------------
drop function if exists public.admin_staff_list();
create or replace function public.admin_staff_list()
returns table (user_id uuid, kind text, login_id text, display_name text, rank text, status text,
               qualified_models text[], locked boolean, last_sign_in_at timestamptz, created_at timestamptz,
               employee_no text, photo_path text)
language plpgsql security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  return query
    select c.user_id, 'crew'::text, c.crew_id, c.display_name, c.rank, c.status, c.qualified_models,
           coalesce(u.banned_until > now(), false), u.last_sign_in_at, c.created_at, c.employee_no, c.photo_path
      from public.crew_profiles c left join auth.users u on u.id = c.user_id
    union all
    select a.user_id, 'admin'::text, a.admin_id, a.display_name, null::text, null::text, '{}'::text[],
           coalesce(u.banned_until > now(), false), u.last_sign_in_at, a.created_at, null::text, null::text
      from public.admin_profiles a left join auth.users u on u.id = a.user_id;
end $$;
revoke all on function public.admin_staff_list() from public, anon;
grant execute on function public.admin_staff_list() to authenticated;

drop function if exists public.flight_crew_roster(text);
create or replace function public.flight_crew_roster(p_flight_uid text)
returns table (user_id uuid, crew_id text, display_name text, is_purser boolean, zone_from int, zone_to int,
               employee_no text, photo_path text)
language plpgsql stable security definer set search_path = public as $$
begin
  if not (exists (select 1 from public.crew_profiles where crew_profiles.user_id = auth.uid()) or public.is_admin()) then
    raise exception 'CREW_ONLY' using errcode = 'P0001';
  end if;
  return query
    select a.user_id, p.crew_id, p.display_name, a.is_purser, a.zone_from, a.zone_to, p.employee_no, p.photo_path
      from public.crew_assignments a join public.crew_profiles p on p.user_id = a.user_id
     where a.flight_uid = p_flight_uid
     order by a.is_purser desc, a.zone_from nulls first, p.crew_id;
end $$;
revoke execute on function public.flight_crew_roster(text) from public, anon;
grant execute on function public.flight_crew_roster(text) to authenticated;

-- 5) 사진 보관함 (비공개) ---------------------------------------------------------------------
insert into storage.buckets (id, name, public) values ('crew-photos', 'crew-photos', false)
on conflict (id) do nothing;

drop policy if exists "crew photos read" on storage.objects;
create policy "crew photos read" on storage.objects for select to authenticated
  using (bucket_id = 'crew-photos'
         and (public.is_admin() or exists (select 1 from public.crew_profiles c where c.user_id = auth.uid())));
drop policy if exists "crew photos insert" on storage.objects;
create policy "crew photos insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'crew-photos' and public.is_admin());
drop policy if exists "crew photos update" on storage.objects;
create policy "crew photos update" on storage.objects for update to authenticated
  using (bucket_id = 'crew-photos' and public.is_admin()) with check (bucket_id = 'crew-photos' and public.is_admin());
drop policy if exists "crew photos delete" on storage.objects;
create policy "crew photos delete" on storage.objects for delete to authenticated
  using (bucket_id = 'crew-photos' and public.is_admin());
