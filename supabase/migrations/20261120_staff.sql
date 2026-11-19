-- v4.6 직원 목록 (UI_SPEC 6.13): 운영 페이지에서 승무원·운영 관리자 계정 추가·정보 수정·비밀번호 초기화·잠금·삭제
-- 20261120_ops_ui.sql 다음에 실행. 여러 번 실행해도 됨.
--
-- 계정 만들기: 운영 페이지가 별도 연결로 '아이디@crew.cabincare.test'(관리자는 @ops.cabincare.test)를 가입시킨 뒤
--   admin_register_staff 가 방금(10분 안) 만든 그 계정을 명단(crew_profiles / admin_profiles)에 넣는다.
--   (서버 비밀 키 없이, tool/create_crew_accounts.dart 와 같은 방식)
-- 비밀번호·잠금·삭제는 운영 관리자만 부를 수 있는 함수가 auth.users 를 직접 고친다.
-- 잠금 = auth.users.banned_until (Supabase 로그인이 거절함) + 로그인된 기기의 세션 지움

create or replace function public.staff_email(p_kind text, p_login_id text)
returns text language sql immutable as $$
  select p_login_id || case p_kind when 'crew' then '@crew.cabincare.test' else '@ops.cabincare.test' end
$$;

-- 직원 한 명: 'crew' / 'admin' / null
create or replace function public.staff_kind(p_user_id uuid)
returns text language sql stable security definer set search_path = public as $$
  select case when exists (select 1 from public.crew_profiles where user_id = p_user_id) then 'crew'
              when exists (select 1 from public.admin_profiles where user_id = p_user_id) then 'admin' end
$$;

create or replace function public.staff_login_id(p_user_id uuid)
returns text language sql stable security definer set search_path = public as $$
  select coalesce((select crew_id from public.crew_profiles where user_id = p_user_id),
                  (select admin_id from public.admin_profiles where user_id = p_user_id))
$$;

-- 1) 목록 --------------------------------------------------------------------
create or replace function public.admin_staff_list()
returns table (user_id uuid, kind text, login_id text, display_name text, rank text, status text,
               qualified_models text[], locked boolean, last_sign_in_at timestamptz, created_at timestamptz)
language plpgsql security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  return query
    select c.user_id, 'crew'::text, c.crew_id, c.display_name, c.rank, c.status, c.qualified_models,
           coalesce(u.banned_until > now(), false), u.last_sign_in_at, c.created_at
      from public.crew_profiles c left join auth.users u on u.id = c.user_id
    union all
    select a.user_id, 'admin'::text, a.admin_id, a.display_name, null::text, null::text, '{}'::text[],
           coalesce(u.banned_until > now(), false), u.last_sign_in_at, a.created_at
      from public.admin_profiles a left join auth.users u on u.id = a.user_id;
end $$;

-- 2) 추가 (가입 직후의 계정을 명단에) ----------------------------------------------
create or replace function public.admin_register_staff(
  p_user_id uuid, p_kind text, p_login_id text, p_name text,
  p_rank text default 'crew', p_models text[] default '{}')
returns void language plpgsql security definer set search_path = public as $$
declare v_email text; v_created timestamptz;
begin
  perform public.ops_require_admin();
  if p_kind not in ('crew', 'admin') then raise exception 'NOT_STAFF' using errcode = 'P0001'; end if;
  if p_login_id !~ '^[a-z0-9_-]{2,20}$' then raise exception 'BAD_LOGIN_ID' using errcode = 'P0001'; end if;
  if exists (select 1 from public.crew_profiles where crew_id = p_login_id)
     or exists (select 1 from public.admin_profiles where admin_id = p_login_id) then
    raise exception 'LOGIN_ID_TAKEN' using errcode = 'P0001';
  end if;
  select email, created_at into v_email, v_created from auth.users where id = p_user_id;
  -- 아이디와 이메일이 맞고, 방금 만든 계정이고, 아직 어느 명단에도 없을 때만
  if v_email is distinct from public.staff_email(p_kind, p_login_id) or v_created < now() - interval '10 minutes'
     or public.staff_kind(p_user_id) is not null then
    raise exception 'NOT_STAFF' using errcode = 'P0001';
  end if;
  if p_kind = 'crew' then
    insert into public.crew_profiles (user_id, crew_id, display_name, rank, status, qualified_models)
    values (p_user_id, p_login_id, trim(p_name), coalesce(p_rank, 'crew'), 'active', coalesce(p_models, '{}'));
  else
    insert into public.admin_profiles (user_id, admin_id, display_name) values (p_user_id, p_login_id, trim(p_name));
  end if;
  insert into public.audit_log (actor, actor_label, action, target, detail)
  values (auth.uid(), public.actor_label(), 'staff.create', p_login_id,
          jsonb_build_object('kind', p_kind, 'display_name', trim(p_name), 'rank', case when p_kind = 'crew' then coalesce(p_rank, 'crew') end));
end $$;

-- 3) 정보 수정 (승무원: 이름·직급·상태·자격 기종 / 관리자: 이름) ---------------------------
create or replace function public.admin_update_staff(
  p_user_id uuid, p_name text, p_rank text default null, p_status text default null, p_models text[] default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_kind text := public.staff_kind(p_user_id); v_old text;
begin
  perform public.ops_require_admin();
  if v_kind is null then raise exception 'NOT_STAFF' using errcode = 'P0001'; end if;
  if v_kind = 'crew' then
    -- crew_profiles 변경 기록은 기존 트리거가 남김
    update public.crew_profiles
       set display_name = trim(p_name), rank = coalesce(p_rank, rank), status = coalesce(p_status, status),
           qualified_models = coalesce(p_models, qualified_models)
     where user_id = p_user_id;
  else
    select display_name into v_old from public.admin_profiles where user_id = p_user_id;
    update public.admin_profiles set display_name = trim(p_name) where user_id = p_user_id;
    if v_old is distinct from trim(p_name) then
      insert into public.audit_log (actor, actor_label, action, target, detail)
      values (auth.uid(), public.actor_label(), 'staff.update', public.staff_login_id(p_user_id),
              jsonb_build_object('display_name', jsonb_build_array(v_old, trim(p_name))));
    end if;
  end if;
end $$;

-- 로그인된 기기의 세션 지우기 (비밀번호 초기화·잠금 뒤 다시 로그인하게)
create or replace function public.staff_end_sessions(p_user_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  delete from auth.sessions where user_id = p_user_id;
exception when undefined_table or insufficient_privilege then null; -- 세션 표가 없거나 권한이 없으면 건너뜀(토큰은 최대 1시간 뒤 만료)
end $$;

-- 4) 비밀번호 초기화 (새 비밀번호는 기록하지 않음) -----------------------------------------
create or replace function public.admin_set_staff_password(p_user_id uuid, p_password text)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  if public.staff_kind(p_user_id) is null then raise exception 'NOT_STAFF' using errcode = 'P0001'; end if;
  if p_password is null or char_length(p_password) < 8 or char_length(p_password) > 72 then
    raise exception 'WEAK_PASSWORD' using errcode = 'P0001';
  end if;
  update auth.users set encrypted_password = extensions.crypt(p_password, extensions.gen_salt('bf')), updated_at = now()
   where id = p_user_id;
  if p_user_id <> auth.uid() then perform public.staff_end_sessions(p_user_id); end if;
  insert into public.audit_log (actor, actor_label, action, target, detail)
  values (auth.uid(), public.actor_label(), 'staff.password', public.staff_login_id(p_user_id), null);
end $$;

-- 마지막 사용 중 운영 관리자인지
create or replace function public.staff_is_last_admin(p_user_id uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admin_profiles where user_id = p_user_id)
     and not exists (select 1 from public.admin_profiles a join auth.users u on u.id = a.user_id
                      where a.user_id <> p_user_id and coalesce(u.banned_until <= now(), true))
$$;

-- 5) 잠금·잠금 해제 -------------------------------------------------------------
create or replace function public.admin_set_staff_locked(p_user_id uuid, p_locked boolean)
returns void language plpgsql security definer set search_path = public as $$
declare v_n int;
begin
  perform public.ops_require_admin();
  if public.staff_kind(p_user_id) is null then raise exception 'NOT_STAFF' using errcode = 'P0001'; end if;
  if p_user_id = auth.uid() then raise exception 'SELF' using errcode = 'P0001'; end if;
  if p_locked then
    if public.staff_is_last_admin(p_user_id) then raise exception 'LAST_ADMIN' using errcode = 'P0001'; end if;
    select count(*) into v_n from public.crew_assignments a join public.flights f on f.id = a.flight_uid
     where a.user_id = p_user_id and f.status in ('scheduled', 'active');
    if v_n > 0 then raise exception 'HAS_ASSIGNMENTS:%', v_n using errcode = 'P0001'; end if;
  end if;
  update auth.users set banned_until = case when p_locked then now() + interval '100 years' end, updated_at = now()
   where id = p_user_id;
  if p_locked then perform public.staff_end_sessions(p_user_id); end if;
  insert into public.audit_log (actor, actor_label, action, target, detail)
  values (auth.uid(), public.actor_label(), case when p_locked then 'staff.lock' else 'staff.unlock' end,
          public.staff_login_id(p_user_id), null);
end $$;

-- 6) 삭제 (비행·편성 기록이 없는 계정만 — 실수로 만든 계정) ----------------------------------
create or replace function public.admin_delete_staff(p_user_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_login text := public.staff_login_id(p_user_id); v_kind text := public.staff_kind(p_user_id);
begin
  perform public.ops_require_admin();
  if v_kind is null then raise exception 'NOT_STAFF' using errcode = 'P0001'; end if;
  if p_user_id = auth.uid() then raise exception 'SELF' using errcode = 'P0001'; end if;
  if public.staff_is_last_admin(p_user_id) then raise exception 'LAST_ADMIN' using errcode = 'P0001'; end if;
  if exists (select 1 from public.crew_assignments where user_id = p_user_id)
     or exists (select 1 from public.audit_log where actor = p_user_id) then -- 비행 시작·종료 등 기록을 남긴 적 있음
    raise exception 'HAS_HISTORY' using errcode = 'P0001';
  end if;
  delete from auth.users where id = p_user_id; -- 명단(crew_profiles / admin_profiles)도 함께 지워짐
  insert into public.audit_log (actor, actor_label, action, target, detail)
  values (auth.uid(), public.actor_label(), 'staff.delete', v_login, jsonb_build_object('kind', v_kind));
end $$;

-- 권한: 운영 관리자만 (함수 안에서도 확인). 보조 함수는 바깥에서 부를 수 없게
revoke all on function public.admin_staff_list() from public, anon;
revoke all on function public.admin_register_staff(uuid, text, text, text, text, text[]) from public, anon;
revoke all on function public.admin_update_staff(uuid, text, text, text, text[]) from public, anon;
revoke all on function public.admin_set_staff_password(uuid, text) from public, anon;
revoke all on function public.admin_set_staff_locked(uuid, boolean) from public, anon;
revoke all on function public.admin_delete_staff(uuid) from public, anon;
grant execute on function public.admin_staff_list() to authenticated;
grant execute on function public.admin_register_staff(uuid, text, text, text, text, text[]) to authenticated;
grant execute on function public.admin_update_staff(uuid, text, text, text, text[]) to authenticated;
grant execute on function public.admin_set_staff_password(uuid, text) to authenticated;
grant execute on function public.admin_set_staff_locked(uuid, boolean) to authenticated;
grant execute on function public.admin_delete_staff(uuid) to authenticated;
revoke all on function public.staff_kind(uuid) from public, anon, authenticated;
revoke all on function public.staff_login_id(uuid) from public, anon, authenticated;
revoke all on function public.staff_end_sessions(uuid) from public, anon, authenticated;
revoke all on function public.staff_is_last_admin(uuid) from public, anon, authenticated;
