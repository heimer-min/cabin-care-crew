-- CABIN CARE v2.2 · 한 번에 여러 물품 요청 + 다시 시작한 운항편의 시작 시각 갱신
-- Supabase 대시보드 → SQL Editor → New query 에 전체를 붙여넣고 Run.
-- 기존 데이터는 지우지 않습니다. 여러 번 실행해도 안전합니다.
--
-- 바뀌는 것
--   1) requests.items (jsonb): 요청 한 건에 담긴 품목 목록
--        [{"category":"drink","category_label":"음료 및 다과","item":"커피","quantity":2,"meal":null}, ...]
--      items가 있으면 서버가 기존 칸(category·category_label·item·quantity·meal)을 요약으로 채운다
--      → 예전 승무원 앱도 '여러 요청 · 커피 ×2 · 담요'처럼 읽을 수 있음. items가 없는 예전 요청은 그대로
--   2) category에 'mixed'(여러 서비스가 섞인 요청) 추가
--   3) start_flight: 종료된 운항편을 다시 시작하면 started_at을 지금으로 → 승객 웹이 그 전 요청을 숨기는 기준

-- 1) 품목 목록 검사 함수 (CHECK 에서 사용)
create or replace function public.valid_request_items(j jsonb)
returns boolean language sql immutable as $$
  select j is null or (
    jsonb_typeof(j) = 'array'
    and jsonb_array_length(j) between 1 and 10
    and not exists (
      select 1 from jsonb_array_elements(j) e
      where jsonb_typeof(e) <> 'object'
         or coalesce(e->>'category', '') not in ('drink','comfort','meal','duty','other')
         or char_length(coalesce(e->>'category_label', '')) not between 1 and 30
         or char_length(coalesce(e->>'item', '')) not between 1 and 40
         or not (case when coalesce(e->>'quantity', '') ~ '^[0-9]{1,2}$'
                      then (e->>'quantity')::int between 1 and 10 else false end)
         or (e ? 'meal' and jsonb_typeof(e->'meal') not in ('null', 'string'))
         or char_length(coalesce(e->>'meal', '')) > 60
    )
  )
$$;

alter table public.requests add column if not exists items jsonb;
alter table public.requests drop constraint if exists requests_items_check;
alter table public.requests add constraint requests_items_check check (public.valid_request_items(items));

alter table public.requests drop constraint if exists requests_category_check;
alter table public.requests add constraint requests_category_check
  check (category in ('drink','comfort','meal','duty','other','mixed'));

-- 2) items → 기존 요약 칸 채우기 (요청이 들어올 때)
create or replace function public.requests_fill_summary()
returns trigger language plpgsql as $$
declare n int; n_cat int; s text; first_line text;
begin
  if new.items is null then return new; end if;
  if not public.valid_request_items(new.items) then
    raise exception 'BAD_ITEMS' using errcode = 'P0001';
  end if;
  n := jsonb_array_length(new.items);
  if n = 1 then
    new.category       := new.items->0->>'category';
    new.category_label := new.items->0->>'category_label';
    new.item           := new.items->0->>'item';
    new.quantity       := (new.items->0->>'quantity')::int;
  else
    select count(distinct e->>'category') into n_cat from jsonb_array_elements(new.items) e;
    if n_cat = 1 then
      new.category       := new.items->0->>'category';
      new.category_label := new.items->0->>'category_label';
    else
      new.category       := 'mixed';
      new.category_label := '여러 요청';
    end if;
    select string_agg((e->>'item') || case when (e->>'quantity')::int > 1 then ' ×' || (e->>'quantity') else '' end, ' · ' order by o)
      into s from jsonb_array_elements(new.items) with ordinality as t(e, o);
    if char_length(s) > 40 then
      first_line := (new.items->0->>'item') ||
        case when (new.items->0->>'quantity')::int > 1 then ' ×' || (new.items->0->>'quantity') else '' end;
      s := left(first_line, 30) || ' 외 ' || (n - 1) || '개';
    end if;
    new.item     := s;
    new.quantity := 1;
  end if;
  new.meal := (select e->>'meal' from jsonb_array_elements(new.items) e
                where coalesce(e->>'meal', '') <> '' limit 1);
  return new;
end $$;

drop trigger if exists requests_fill_summary on public.requests;
create trigger requests_fill_summary before insert on public.requests
  for each row execute function public.requests_fill_summary();

-- 3) 비행 시작: 종료됐던 같은 운항편을 다시 시작하면 시작 시각을 새로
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

  insert into public.flights (id, flight_no, flight_date, tail_no, status, started_at)
  values (v_id, p_flight_no, p_flight_date, p_tail_no, 'active', now())
  on conflict (id) do update
    set tail_no = excluded.tail_no, status = 'active', ended_at = null,
        started_at = case when flights.status = 'closed' then now() else flights.started_at end
  returning * into v_row;
  return v_row;
end $$;

grant execute on function public.start_flight(text, date, text, boolean) to anon, authenticated;
