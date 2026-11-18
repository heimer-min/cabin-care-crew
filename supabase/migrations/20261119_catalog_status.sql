-- CABIN CARE v4 5단계 · 메뉴·서비스 제공 여부 (품절·제공 중단)
-- Supabase 대시보드 → SQL Editor → New query 에 전체를 붙여넣고 Run.
-- 먼저 1~3단계(20261119_ops_flights · crew_assign · bookings_ops)가 실행돼 있어야 합니다.
-- 기존 데이터는 지우지 않습니다. 여러 번 실행해도 안전합니다.
-- ⚠️ 앞 단계 SQL을 다시 실행했다면 그 뒤 단계 SQL(이 파일 포함)도 차례로 다시 실행하세요(변경 기록 함수가 예전 모양으로 돌아가므로).
--
-- 바뀌는 것
--   catalog_status : (새) 지금 제공하지 않는 항목 목록. 행이 있으면 품절·제공 중단, 지우면 다시 제공
--                    kind 'item' = 음료·편의용품 항목(category + 한국어 이름), kind 'meal' = 기내식('첫 번째 식사 · 비빔밥')
--                    누구나 읽고(앱·웹이 화면에서 막음), 운영 관리자만 쓰기
--   requests 트리거 : 품절 항목이 든 요청은 ITEM_UNAVAILABLE:<이름> 으로 거절
--   변경 기록       : 품절 켜기·끄기도 audit_log 에
--
-- 앱 영향: 지금 설치된 앱·웹은 품절 표시를 못 하지만, 품절 항목을 보내면 서버가 거절해 '보내지 못했습니다'가 뜬다.

create table if not exists public.catalog_status (
  kind       text not null check (kind in ('item', 'meal')),
  category   text not null default '' check (category in ('', 'drink', 'comfort')),
  name       text not null check (char_length(name) between 1 and 60),
  note       text check (note is null or char_length(note) <= 30),
  updated_at timestamptz not null default now(),
  updated_by text,               -- '김운영 (admin01)'
  primary key (kind, category, name),
  constraint catalog_status_kind_category_check check ((kind = 'item') = (category <> ''))
);

create or replace function public.catalog_status_stamp()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  new.updated_at := now();
  new.updated_by := public.actor_label();
  return new;
end $$;
drop trigger if exists catalog_status_stamp on public.catalog_status;
create trigger catalog_status_stamp before insert or update on public.catalog_status
  for each row execute function public.catalog_status_stamp();

alter table public.catalog_status enable row level security;
drop policy if exists "public read" on public.catalog_status;
create policy "public read" on public.catalog_status for select to anon, authenticated using (true);
drop policy if exists "admin write" on public.catalog_status;
create policy "admin write" on public.catalog_status for all to authenticated using (public.is_admin()) with check (public.is_admin());
revoke all on public.catalog_status from anon, authenticated;
grant select on public.catalog_status to anon, authenticated;
grant insert, update (note), delete on public.catalog_status to authenticated;

-- 품절 항목이 든 요청 거절 (QR 웹·고객 앱 모두). 품목 목록(items)이 있으면 그것을, 없으면 예전 요약 칸을 본다
create or replace function public.requests_check_available()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_bad text;
begin
  select coalesce(cs.name, '') into v_bad
    from (
      select e->>'category' as category, e->>'item' as item, nullif(e->>'meal', '') as meal
        from jsonb_array_elements(coalesce(new.items, '[]'::jsonb)) e
      union all
      select new.category, new.item, nullif(new.meal, '') where new.items is null
    ) l
    join public.catalog_status cs
      on (cs.kind = 'item' and cs.category = l.category and cs.name = l.item)
      or (cs.kind = 'meal' and cs.name = l.meal)
   limit 1;
  if v_bad is not null then
    raise exception 'ITEM_UNAVAILABLE:%', v_bad using errcode = 'P0001';
  end if;
  return new;
end $$;
drop trigger if exists requests_check_available on public.requests;
create trigger requests_check_available before insert on public.requests
  for each row execute function public.requests_check_available();

revoke execute on function public.catalog_status_stamp() from public, anon, authenticated;
revoke execute on function public.requests_check_available() from public, anon, authenticated;

-- 변경 기록 (대상: 'meal 첫 번째 식사 · 비빔밥' / 'drink 커피') — 기록 함수에 이 표의 대상 이름 처리를 더함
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

drop trigger if exists audit_catalog_status on public.catalog_status;
create trigger audit_catalog_status after insert or update or delete on public.catalog_status
  for each row execute function public.audit_row();

-- 확인
select kind, category, name, note from public.catalog_status order by kind, category, name;
