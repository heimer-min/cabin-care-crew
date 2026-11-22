-- CABIN CARE · Supabase 스키마 (v4 — 운항편·기체 번호 + 여러 물품 + 운항 스케줄·예약 + 운영 페이지)
-- 이미 쓰던 DB면 이 파일 대신 migrations/ 의 파일을 날짜 순서대로 실행하면 된다
--   (v2.0/v2.1 → 20261118_multi_items.sql → 20261118_schedule_bookings.sql → 20261118_crew_profiles.sql → 20261118_app_config.sql → 20261119_ops_flights.sql → 20261119_crew_assign.sql → 20261119_bookings_ops.sql → 20261119_catalog_status.sql). 시연 노선은 20261119_ops_flights.sql, 운항편은 운영 페이지(admin-web)에서 만든다.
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
  created_at timestamptz not null default now(),
  in_service boolean not null default true          -- 정비 중이면 false (운항편 배정 불가, v4)
);

-- 편명 규칙 (v4.5): 항공사 코드 2자리 + 숫자 1~4자리 + 접미 문자 0~1개 (KE901, KE9901, KE901D). 같은 날 같은 편명은 1편(id = 편명-날짜)
create or replace function public.valid_flight_no(p text)
returns boolean language sql immutable as $$ select p ~ '^[A-Z0-9]{2}[0-9]{1,4}[A-Z]?$' $$;

-- 2) 운항편 --------------------------------------------------------------
create table if not exists public.flights (
  id          text primary key,                       -- 'KE901-20261112'
  flight_no   text not null constraint flights_flight_no_check check (public.valid_flight_no(flight_no)),
  flight_date date not null,
  tail_no     text not null references public.aircraft(tail_no),
  status      text not null default 'active' constraint flights_status_check
              check (status in ('scheduled', 'active', 'closed', 'cancelled')),   -- 예정(티켓 판매) → 운항 중 → 종료, 또는 결항(v4)
  started_at  timestamptz not null default now(),
  ended_at    timestamptz,
  -- 스케줄 (승무원이 바로 시작한 운항편은 비어 있음)
  origin      text,          -- 출발 공항 코드 (ICN)
  destination text,          -- 도착 공항 코드 (NRT)
  dep_time    timestamptz,
  arr_time    timestamptz,
  price       int,           -- 시연용 가격(원)
  sched_dep_time timestamptz, -- 처음 정한 출발 시각 (지연 표시용, v4)
  cancelled_at   timestamptz,
  check (id = flight_no || '-' || to_char(flight_date, 'YYYYMMDD')),
  constraint flights_schedule_check check (
    (origin is null or origin ~ '^[A-Z]{3}$') and (destination is null or destination ~ '^[A-Z]{3}$')
    and (price is null or price >= 0) and (dep_time is null or arr_time is null or arr_time > dep_time))
);  -- 비즈니스석 가격 business_price는 아래 v4.9 부분에서 추가
create index if not exists flights_date_idx on public.flights (flight_date, dep_time);
-- 기체 하나에 운항 중인 비행은 하나만
create unique index if not exists flights_one_active_per_tail
  on public.flights (tail_no) where status = 'active';

-- 2-1) 예약(티켓) -----------------------------------------------------------
-- 좌석 번호 검사 — 시연용 좌석 배치(packages/cabin_core/lib/models/cabin_layout.dart의 demoCabin)와 같아야 함
--    (시연 브랜치 B777-300ER, 실제 배치도) 일등석 1–2열 A·D·E·J / 프레스티지 7–15열(13열 없음) A·B·D·E·F·H·J
--    일반석 28–53열 A–H·J (41열은 가운데 D·E·F 없음, 52·53열은 C·G 없음)
create or replace function public.valid_seat(s text)
returns boolean language sql immutable as $$
  select coalesce(
    s ~ '^[12][ADEJ]$'
    or s ~ '^([789]|1[01245])[ABDEFHJ]$'
    or s ~ '^(2[89]|3[0-9]|40|4[2-9]|5[01])[A-HJ]$'
    or s ~ '^41[ABCGHJ]$'
    or s ~ '^5[23][ABDEFHJ]$', false)
$$;

create table if not exists public.bookings (
  id             uuid primary key default gen_random_uuid(),
  pnr            text not null unique check (pnr ~ '^[A-Z0-9]{6}$'),           -- 예약번호
  user_id        uuid not null references auth.users(id) on delete cascade,   -- 구매한 회원
  flight_uid     text not null references public.flights(id),
  seat           text not null check (public.valid_seat(seat)),
  passenger_name text not null check (char_length(passenger_name) between 1 and 40),
  price          int  not null default 0 check (price >= 0),
  status         text not null default 'confirmed' check (status in ('confirmed', 'cancelled')),
  created_at     timestamptz not null default now(),
  cancelled_at   timestamptz,
  rebooked_from  text,          -- 옮겨 오기 전 운항편 (v4 3단계 결항 변경, v4.7 승객 변경)
  rebooked_at    timestamptz,
  rebook_kind    text check (rebook_kind in ('cancel', 'change')),   -- 결항 변경 / 승객이 바꿈 (v4.7)
  hidden_at      timestamptz    -- 승객이 목록에서 숨김 (지난·취소·결항 티켓만, 행은 그대로, v4.7)
);
-- 같은 운항편의 같은 좌석은 한 번만 (취소된 예약은 제외)
create unique index if not exists bookings_one_seat on public.bookings (flight_uid, seat) where status = 'confirmed';
create index if not exists bookings_user_idx on public.bookings (user_id, created_at desc);


-- 2-2) 승무원 명단 (v3.2 승무원 로그인) — 여기 있는 계정만 승무원 앱에 로그인. 시연 계정 넣기는 migrations/20261118_crew_profiles.sql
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

-- 3) 요청 ----------------------------------------------------------------
-- 품목 목록(items) 검사: 1~10개, 각 {category, category_label, item, quantity 1~10, meal}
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

create table if not exists public.requests (
  id             uuid primary key default gen_random_uuid(),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  flight_uid     text not null references public.flights(id),   -- 운항편 (트리거가 채움)
  tail_no        text not null,                                  -- 기체 번호 (QR 값)
  flight         text not null check (char_length(flight) between 1 and 10),  -- 편명 (트리거가 채움, 표시용)
  seat           text not null check (seat ~ '^[1-9][0-9]{0,2}[A-Z]$'),
  -- 아래 다섯 칸은 items가 있으면 서버가 채우는 요약 (여러 서비스가 섞이면 category = 'mixed', '여러 요청')
  category       text not null constraint requests_category_check
                 check (category in ('drink','comfort','meal','duty','other','mixed')),
  category_label text not null check (char_length(category_label) <= 30),
  item           text not null check (char_length(item) <= 40),
  meal           text check (meal is null or char_length(meal) <= 60),
  quantity       int  not null default 1 check (quantity between 1 and 10),
  note           text check (note is null or char_length(note) <= 300),
  items          jsonb constraint requests_items_check check (public.valid_request_items(items)),  -- 품목 목록 (v2.2)
  booking_id     uuid references public.bookings(id) on delete set null,   -- 고객 앱(티켓)으로 보낸 요청 (v3.0)
  passenger_name text constraint requests_passenger_name_check
                 check (passenger_name is null or char_length(passenger_name) <= 40),  -- 예약의 탑승객 이름 (트리거가 채움)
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

-- 요청이 들어오면 운항편을 붙임: 티켓(booking_id)이면 예약 확인 후 예약 값으로, QR이면 기체의 운항 중인 운항편
create or replace function public.requests_assign_flight()
returns trigger language plpgsql security definer set search_path = public as $$
declare f public.flights; b public.bookings;
begin
  -- 탑승객 이름은 받지도 복사하지도 않는다 (이름은 예약 표에만, v4 3단계)
  new.passenger_name := null;
  -- 고객 앱(티켓): 내 예약인지 확인하고 운항편·기체·좌석을 예약 값으로
  if new.booking_id is not null then
    select * into b from public.bookings where id = new.booking_id;
    if not found or b.user_id is distinct from auth.uid() or b.status <> 'confirmed' then
      raise exception 'BAD_BOOKING' using errcode = 'P0001';
    end if;
    select * into f from public.flights where id = b.flight_uid;
    if f.status <> 'active' then
      raise exception 'NO_ACTIVE_FLIGHT' using errcode = 'P0001';
    end if;
    new.flight_uid := f.id;
    new.flight := f.flight_no;
    new.tail_no := f.tail_no;
    new.seat := b.seat;
    return new;
  end if;
  -- 좌석 QR(웹): 기체 번호로 운항 중인 운항편을 찾음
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

-- items(품목 목록)가 있으면 기존 요약 칸을 채움 → 예전 승무원 앱도 '여러 요청 · 커피 ×2 · 담요'로 읽음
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
  if exists (select 1 from public.flights where id = v_id and status = 'cancelled') then
    raise exception 'FLIGHT_CANCELLED' using errcode = 'P0001';
  end if;
  perform public.ops_check_purser(v_id);

  insert into public.aircraft (tail_no) values (p_tail_no) on conflict do nothing;

  select * into v_cur from public.flights where tail_no = p_tail_no and status = 'active';
  if found and v_cur.id <> v_id then
    if not p_replace then
      raise exception 'TAIL_BUSY:%', v_cur.id using errcode = 'P0001';
    end if;
    update public.flights set status = 'closed', ended_at = now() where id = v_cur.id;
  end if;

  -- 같은 운항편이 다른 기체에서 운항 중이었으면(기체 교체) 이 기체로 옮긴다
  -- 예정·종료됐던 운항편을 시작하면 시작 시각을 새로 (승객 웹은 이 시각 이전 요청을 숨김)
  insert into public.flights (id, flight_no, flight_date, tail_no, status, started_at)
  values (v_id, p_flight_no, p_flight_date, p_tail_no, 'active', now())
  on conflict (id) do update
    set tail_no = excluded.tail_no, status = 'active', ended_at = null,
        started_at = case when flights.status <> 'active' then now() else flights.started_at end
  returning * into v_row;
  return v_row;
end $$;

create or replace function public.end_flight(p_id text)
returns public.flights language plpgsql security definer set search_path = public as $$
declare v_row public.flights;
begin
  perform public.ops_check_purser(p_id);
  update public.flights set status = 'closed', ended_at = now()
   where id = p_id and status = 'active'
  returning * into v_row;
  if not found then
    select * into v_row from public.flights where id = p_id;
  end if;
  return v_row;
end $$;

-- 5-1) 티켓 사기·취소·팔린 좌석 (고객 앱) ---------------------------------------
-- 티켓 사기: 로그인 필요, 예정·운항 중 운항편, 빈 좌석
create or replace function public.book_ticket(p_flight_uid text, p_seat text, p_name text)
returns public.bookings language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  f public.flights;
  v_row public.bookings;
  v_pnr text;
  v_price int;
  chars constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';   -- 헷갈리는 I·O·0·1 제외
begin
  if v_uid is null then raise exception 'LOGIN_REQUIRED' using errcode = 'P0001'; end if;
  p_seat := upper(regexp_replace(coalesce(p_seat, ''), '\s', '', 'g'));
  p_name := btrim(coalesce(p_name, ''));
  if char_length(p_name) not between 1 and 40 then raise exception 'BAD_NAME' using errcode = 'P0001'; end if;
  if not public.valid_seat(p_seat) then raise exception 'BAD_SEAT' using errcode = 'P0001'; end if;
  select * into f from public.flights where id = p_flight_uid;
  if not found or f.status in ('closed', 'cancelled') then raise exception 'FLIGHT_NOT_OPEN' using errcode = 'P0001'; end if;
  v_price := case when public.seat_cabin(p_seat) = 'business'
                  then coalesce(f.business_price, coalesce(f.price, 0) * 3) else coalesce(f.price, 0) end;
  loop
    select string_agg(substr(chars, 1 + floor(random() * length(chars))::int, 1), '') into v_pnr
      from generate_series(1, 6);
    exit when not exists (select 1 from public.bookings where pnr = v_pnr);
  end loop;
  begin
    insert into public.bookings (pnr, user_id, flight_uid, seat, passenger_name, price)
    values (v_pnr, v_uid, f.id, p_seat, p_name, v_price)
    returning * into v_row;
  exception when unique_violation then
    raise exception 'SEAT_TAKEN' using errcode = 'P0001';
  end;
  return v_row;
end $$;

-- 티켓 취소: 내 예약, 출발 전(예정)인 운항편만
create or replace function public.cancel_ticket(p_id uuid)
returns public.bookings language plpgsql security definer set search_path = public as $$
declare v_row public.bookings;
begin
  update public.bookings b set status = 'cancelled', cancelled_at = now()
   where b.id = p_id and b.user_id = auth.uid() and b.status = 'confirmed'
     and exists (select 1 from public.flights f where f.id = b.flight_uid and f.status in ('scheduled', 'cancelled'))
  returning * into v_row;
  if not found then raise exception 'CANNOT_CANCEL' using errcode = 'P0001'; end if;
  return v_row;
end $$;

-- 팔린 좌석 번호만 (다른 승객의 이름·예약번호는 보이지 않음)
create or replace function public.taken_seats(p_flight_uid text)
returns setof text language sql stable security definer set search_path = public as $$
  select seat from public.bookings where flight_uid = p_flight_uid and status = 'confirmed'
$$;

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

-- 예약: 본인 것만 조회, 추가·변경은 함수로만
alter table public.bookings enable row level security;
drop policy if exists "own select" on public.bookings;
create policy "own select" on public.bookings for select to authenticated using (user_id = auth.uid());
revoke all on public.bookings from anon, authenticated;
grant select on public.bookings to authenticated;
revoke execute on function public.book_ticket(text, text, text) from public, anon;
revoke execute on function public.cancel_ticket(uuid) from public, anon;
grant execute on function public.book_ticket(text, text, text) to authenticated;
grant execute on function public.cancel_ticket(uuid) to authenticated;
grant execute on function public.taken_seats(text) to anon, authenticated;

-- 6-1) 앱 설정 (v3.3: AI 서버 주소) — 읽기는 누구나, 쓰기는 승무원 계정만 set_app_config로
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

-- ===================================================================
-- v4 항공사 운영 페이지 (migrations/20261119_ops_flights.sql 과 같은 내용) — docs/DESIGN_V4.md
-- ===================================================================

-- 1) 운영 관리자 명단 ------------------------------------------------------
create table if not exists public.admin_profiles (
  user_id      uuid primary key references auth.users(id) on delete cascade,
  admin_id     text not null unique check (admin_id ~ '^[a-z0-9_-]{2,20}$'),      -- 로그인 아이디 (admin01)
  display_name text not null check (char_length(display_name) between 1 and 30),
  created_at   timestamptz not null default now()
);
alter table public.admin_profiles enable row level security;
drop policy if exists "own select" on public.admin_profiles;
create policy "own select" on public.admin_profiles for select to authenticated using (user_id = auth.uid());
revoke all on public.admin_profiles from anon, authenticated;
grant select on public.admin_profiles to authenticated;   -- 명단 추가는 SQL Editor에서만

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admin_profiles where user_id = auth.uid())
$$;
revoke execute on function public.is_admin() from public;
grant execute on function public.is_admin() to anon, authenticated;

-- 2) 공항 시간대 ------------------------------------------------------------
create table if not exists public.airports (
  code text primary key check (code ~ '^[A-Z]{3}$'),
  tz   text not null default 'Asia/Seoul'
);
insert into public.airports (code, tz) values
  ('ICN', 'Asia/Seoul'), ('GMP', 'Asia/Seoul'), ('CJU', 'Asia/Seoul'),
  ('NRT', 'Asia/Tokyo'), ('KIX', 'Asia/Tokyo')
on conflict (code) do nothing;
alter table public.airports enable row level security;
drop policy if exists "public read" on public.airports;
create policy "public read" on public.airports for select to anon, authenticated using (true);
drop policy if exists "admin write" on public.airports;
create policy "admin write" on public.airports for all to authenticated using (public.is_admin()) with check (public.is_admin());
revoke all on public.airports from anon, authenticated;
grant select on public.airports to anon, authenticated;
grant insert, update on public.airports to authenticated;

-- 3) 기체: 운영 관리자만 추가·수정 -------------------------------------------
drop policy if exists "admin insert" on public.aircraft;
create policy "admin insert" on public.aircraft for insert to authenticated with check (public.is_admin());
drop policy if exists "admin update" on public.aircraft;
create policy "admin update" on public.aircraft for update to authenticated using (public.is_admin()) with check (public.is_admin());
grant insert, update (model, in_service) on public.aircraft to authenticated;

-- 4) 노선(정기 스케줄) -------------------------------------------------------
create table if not exists public.routes (
  id           uuid primary key default gen_random_uuid(),           -- v4.5: 같은 편명이 기간(시즌)별로 여러 줄
  flight_no    text not null constraint routes_flight_no_check check (public.valid_flight_no(flight_no)),
  origin       text not null references public.airports(code),
  destination  text not null references public.airports(code),
  dep_local    time not null,                                         -- 출발 공항 현지 시각
  duration_min int  not null check (duration_min between 10 and 1200),
  days         int[] not null default '{1,2,3,4,5,6,7}'               -- 운항 요일 (1=월 … 7=일)
               check (days <@ array[1,2,3,4,5,6,7] and cardinality(days) between 1 and 7),
  valid_from   date not null,
  valid_to     date not null,
  default_tail text references public.aircraft(tail_no),
  price        int  not null default 0 check (price >= 0),                 -- 일반석
  business_price int check (business_price >= 0),                        -- 비즈니스석 (v4.9)
  active       boolean not null default true,
  updated_at   timestamptz not null default now(),
  constraint routes_airports_check check (origin <> destination),
  constraint routes_dates_check check (valid_to >= valid_from)
);
alter table public.routes enable row level security;
drop policy if exists "public read" on public.routes;
create policy "public read" on public.routes for select to anon, authenticated using (true);
drop policy if exists "admin write" on public.routes;
create policy "admin write" on public.routes for all to authenticated using (public.is_admin()) with check (public.is_admin());
revoke all on public.routes from anon, authenticated;
grant select on public.routes to anon, authenticated;
grant insert, update, delete on public.routes to authenticated;

drop trigger if exists routes_touch on public.routes;
create trigger routes_touch before update on public.routes
  for each row execute function public.touch_updated_at();

-- 같은 편명의 기간(시즌)은 겹치면 안 됨 (v4.5)
create index if not exists routes_flight_no_idx on public.routes (flight_no, valid_from);

create or replace function public.routes_check_period()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_other public.routes;
begin
  select * into v_other from public.routes
   where flight_no = new.flight_no and id <> new.id
     and valid_from <= new.valid_to and new.valid_from <= valid_to
   limit 1;
  if found then
    raise exception 'ROUTE_PERIOD_OVERLAP:%', new.flight_no || ' ' || to_char(v_other.valid_from, 'MM/DD') || '~' || to_char(v_other.valid_to, 'MM/DD')
      using errcode = 'P0001';
  end if;
  return new;
end $$;
drop trigger if exists routes_check_period on public.routes;
create trigger routes_check_period before insert or update on public.routes
  for each row execute function public.routes_check_period();


-- 지금 DB에 있는 시연 노선을 그대로 (현지 시각·소요 시간·기체·가격은 기존 운항편과 같음)
insert into public.routes (flight_no, origin, destination, dep_local, duration_min, valid_from, valid_to, default_tail, price)
select v.* from (values
  ('KE901',  'ICN', 'NRT', time '09:00', 145, date '2026-11-18', date '2026-12-31', 'HL8250', 280000),
  ('KE902',  'NRT', 'ICN', time '13:00', 155, date '2026-11-18', date '2026-12-31', 'HL8250', 280000),
  ('KE723',  'ICN', 'KIX', time '10:30', 110, date '2026-11-18', date '2026-12-31', 'HL7788', 250000),
  ('KE724',  'KIX', 'ICN', time '14:00', 120, date '2026-11-18', date '2026-12-31', 'HL7788', 250000),
  ('KE1201', 'GMP', 'CJU', time '08:00',  70, date '2026-11-18', date '2026-12-31', 'HL7777',  89000),
  ('KE1206', 'CJU', 'GMP', time '10:30',  70, date '2026-11-18', date '2026-12-31', 'HL7777',  89000),
  ('ZZ801',  'ICN', 'NRT', time '07:00', 145, date '2026-11-18', date '2026-12-31', 'HLTEST',   1000)
) as v(flight_no, origin, destination, dep_local, duration_min, valid_from, valid_to, default_tail, price)
where exists (select 1 from public.aircraft a where a.tail_no = v.default_tail)
  and not exists (select 1 from public.routes r where r.flight_no = v.flight_no);

create index if not exists flights_tail_time_idx on public.flights (tail_no, dep_time);

-- 6) 변경 기록 ----------------------------------------------------------------
create table if not exists public.audit_log (
  id          bigint generated always as identity primary key,
  at          timestamptz not null default now(),
  actor       uuid,
  actor_label text,            -- '김운영 (admin01)' · '김하늘 (crew01)' · '회원' · '로그인 없음'
  action      text not null,   -- 'flights.update' · 'flights.status' · 'routes.insert' · 'flights.generate' …
  target      text,            -- 'KE901-20261119' · 'KE901' · 'HL8250'
  detail      jsonb            -- 바뀐 칸만 {"칸": [이전, 이후]} / 추가·삭제는 행 전체
);
create index if not exists audit_log_at_idx on public.audit_log (at desc);
alter table public.audit_log enable row level security;
drop policy if exists "admin read" on public.audit_log;
create policy "admin read" on public.audit_log for select to authenticated using (public.is_admin());
revoke all on public.audit_log from anon, authenticated;
grant select on public.audit_log to authenticated;   -- 쓰기는 아래 트리거·함수만

create or replace function public.actor_label()
returns text language sql stable security definer set search_path = public as $$
  select coalesce(
    (select display_name || ' (' || admin_id || ')' from public.admin_profiles where user_id = auth.uid()),
    (select display_name || ' (' || crew_id || ')' from public.crew_profiles where user_id = auth.uid()),
    case when auth.uid() is null then '로그인 없음' else '회원' end)
$$;

create or replace function public.audit_row()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_old jsonb; v_new jsonb; v_diff jsonb; v_action text; v_target text;
begin
  -- 정기 스케줄로 한꺼번에 만들 때는 줄마다 남기지 않고 함수가 한 줄로 남긴다
  if tg_op = 'INSERT' and coalesce(current_setting('cabin.bulk', true), '') = '1' then
    return new;
  end if;
  -- 승무원 편성을 한 번에 저장할 때도 함수(admin_save_flight_crew)가 한 줄로 남긴다
  if tg_table_name = 'crew_assignments' and coalesce(current_setting('cabin.crew_bulk', true), '') = '1' then
    return coalesce(new, old);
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
  elsif tg_table_name = 'routes' then
    v_target := coalesce(v_new ->> 'flight_no', v_old ->> 'flight_no');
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

drop trigger if exists audit_routes on public.routes;
create trigger audit_routes after insert or update or delete on public.routes
  for each row execute function public.audit_row();
drop trigger if exists audit_aircraft on public.aircraft;
create trigger audit_aircraft after insert or update or delete on public.aircraft
  for each row execute function public.audit_row();
drop trigger if exists audit_flights on public.flights;
create trigger audit_flights after insert or update or delete on public.flights
  for each row execute function public.audit_row();

-- 7) 운영 함수 (모두 운영 관리자만) -------------------------------------------
create or replace function public.ops_require_admin()
returns void language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() then raise exception 'ADMIN_ONLY' using errcode = 'P0001'; end if;
end $$;

-- 같은 기체가 겹치는 시간에 다른 운항편(예정·운항 중)에 배정돼 있으면 그 운항편 id
create or replace function public.ops_tail_conflict(p_tail text, p_dep timestamptz, p_arr timestamptz, p_except text)
returns text language sql stable security definer set search_path = public as $$
  select id from public.flights
   where tail_no = p_tail and status in ('scheduled', 'active') and id is distinct from p_except
     and dep_time is not null and arr_time is not null
     and dep_time < p_arr and arr_time > p_dep
   order by dep_time limit 1
$$;

create or replace function public.ops_check_tail(p_tail text, p_dep timestamptz, p_arr timestamptz, p_except text)
returns void language plpgsql stable security definer set search_path = public as $$
declare v_busy text;
begin
  if not exists (select 1 from public.aircraft where tail_no = p_tail) then
    raise exception 'BAD_TAIL_NO' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.aircraft where tail_no = p_tail and in_service) then
    raise exception 'TAIL_UNAVAILABLE' using errcode = 'P0001';
  end if;
  v_busy := public.ops_tail_conflict(p_tail, p_dep, p_arr, p_except);
  if v_busy is not null then raise exception 'TAIL_OVERLAP:%', v_busy using errcode = 'P0001'; end if;
end $$;

-- 현지 날짜·시각 → 실제 시각 (출발 공항 시간대 기준)
create or replace function public.ops_local_time(p_date date, p_time time, p_airport text, p_day_offset int default 0)
returns timestamptz language sql stable security definer set search_path = public as $$
  select ((p_date + p_day_offset) + p_time)
         at time zone coalesce((select tz from public.airports where code = p_airport), 'Asia/Seoul')
$$;

-- 정기 스케줄로 운항편 만들기: 기간 안의 운항 요일마다 '예정' 운항편 (이미 있는 날짜는 건너뜀). 만든 수를 돌려줌
create or replace function public.admin_generate_flights(p_from date, p_to date, p_flight_nos text[] default null)
returns int language plpgsql security definer set search_path = public as $$
declare r public.routes; d date; v_id text; v_dep timestamptz; v_arr timestamptz; v_n int := 0; v_made text[] := '{}';
begin
  perform public.ops_require_admin();
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 30 then
    raise exception 'BAD_RANGE' using errcode = 'P0001';
  end if;
  perform set_config('cabin.bulk', '1', true);
  for r in select * from public.routes
            where active and (p_flight_nos is null or flight_no = any (p_flight_nos))
            order by flight_no loop
    for d in select g::date from generate_series(greatest(p_from, r.valid_from), least(p_to, r.valid_to), interval '1 day') g loop
      continue when not (extract(isodow from d)::int = any (r.days));
      v_id := r.flight_no || '-' || to_char(d, 'YYYYMMDD');
      continue when exists (select 1 from public.flights where id = v_id);
      if r.default_tail is null then
        raise exception 'NO_DEFAULT_TAIL:%', r.flight_no using errcode = 'P0001';
      end if;
      v_dep := public.ops_local_time(d, r.dep_local, r.origin);
      v_arr := v_dep + make_interval(mins => r.duration_min);
      perform public.ops_check_tail(r.default_tail, v_dep, v_arr, v_id);
      insert into public.flights (id, flight_no, flight_date, tail_no, status, started_at,
                                  origin, destination, dep_time, arr_time, sched_dep_time, price, business_price)
      values (v_id, r.flight_no, d, r.default_tail, 'scheduled', now(),
              r.origin, r.destination, v_dep, v_arr, v_dep, r.price, coalesce(r.business_price, r.price * 3));
      v_n := v_n + 1;
      v_made := v_made || v_id;
    end loop;
  end loop;
  perform set_config('cabin.bulk', '', true);
  if v_n > 0 then
    insert into public.audit_log (actor, actor_label, action, target, detail)
    values (auth.uid(), public.actor_label(), 'flights.generate',
            to_char(p_from, 'MM/DD') || ' ~ ' || to_char(p_to, 'MM/DD'),
            jsonb_build_object('count', v_n, 'flights', to_jsonb(v_made)));
  end if;
  return v_n;
end $$;

-- 임시편 만들기 (노선에 없는 편명도 가능)
create or replace function public.admin_create_flight(
  p_flight_no text, p_date date, p_origin text, p_destination text,
  p_dep_local time, p_duration_min int, p_tail text, p_price int, p_business_price int default null)
returns public.flights language plpgsql security definer set search_path = public as $$
declare v_id text; v_dep timestamptz; v_arr timestamptz; v_row public.flights;
begin
  perform public.ops_require_admin();
  p_flight_no := upper(regexp_replace(coalesce(p_flight_no, ''), '[^A-Za-z0-9]', '', 'g'));
  p_tail := upper(coalesce(p_tail, ''));
  if not public.valid_flight_no(p_flight_no) then raise exception 'BAD_FLIGHT_NO' using errcode = 'P0001'; end if;
  if p_date is null or p_dep_local is null then raise exception 'BAD_DATE' using errcode = 'P0001'; end if;
  if p_origin = p_destination or not exists (select 1 from public.airports where code = p_origin)
     or not exists (select 1 from public.airports where code = p_destination) then
    raise exception 'BAD_AIRPORT' using errcode = 'P0001';
  end if;
  if p_duration_min is null or p_duration_min not between 10 and 1200 then raise exception 'BAD_DURATION' using errcode = 'P0001'; end if;
  if p_price is null or p_price < 0 or coalesce(p_business_price, 0) < 0 then raise exception 'BAD_PRICE' using errcode = 'P0001'; end if;
  v_id := p_flight_no || '-' || to_char(p_date, 'YYYYMMDD');
  if exists (select 1 from public.flights where id = v_id) then raise exception 'FLIGHT_EXISTS' using errcode = 'P0001'; end if;
  v_dep := public.ops_local_time(p_date, p_dep_local, p_origin);
  v_arr := v_dep + make_interval(mins => p_duration_min);
  perform public.ops_check_tail(p_tail, v_dep, v_arr, v_id);
  insert into public.flights (id, flight_no, flight_date, tail_no, status, started_at,
                              origin, destination, dep_time, arr_time, sched_dep_time, price, business_price)
  values (v_id, p_flight_no, p_date, p_tail, 'scheduled', now(),
          p_origin, p_destination, v_dep, v_arr, v_dep, p_price, coalesce(p_business_price, p_price * 3))
  returning * into v_row;
  return v_row;
end $$;

-- 예정 운항편 수정: 기체 · 출발(현지 시각, 다음 날이면 p_dep_day_offset = 1) · 소요 시간 · 가격
-- 출발을 늦추면 sched_dep_time(원래 시각)은 그대로 → 화면에 '지연 +N분'
create or replace function public.admin_update_flight(
  p_id text, p_tail text, p_dep_local time, p_dep_day_offset int, p_duration_min int, p_price int, p_business_price int default null)
returns public.flights language plpgsql security definer set search_path = public as $$
declare f public.flights; v_dep timestamptz; v_arr timestamptz; v_row public.flights;
begin
  perform public.ops_require_admin();
  select * into f from public.flights where id = p_id;
  if not found then raise exception 'NO_FLIGHT' using errcode = 'P0001'; end if;
  if f.status <> 'scheduled' then raise exception 'NOT_SCHEDULED' using errcode = 'P0001'; end if;
  if f.origin is null then raise exception 'NO_SCHEDULE' using errcode = 'P0001'; end if;
  if p_duration_min is null or p_duration_min not between 10 and 1200 then raise exception 'BAD_DURATION' using errcode = 'P0001'; end if;
  if p_price is null or p_price < 0 or coalesce(p_business_price, 0) < 0 then raise exception 'BAD_PRICE' using errcode = 'P0001'; end if;
  if coalesce(p_dep_day_offset, 0) not between 0 and 1 then raise exception 'BAD_DATE' using errcode = 'P0001'; end if;
  p_tail := upper(coalesce(p_tail, ''));
  v_dep := public.ops_local_time(f.flight_date, p_dep_local, f.origin, coalesce(p_dep_day_offset, 0));
  v_arr := v_dep + make_interval(mins => p_duration_min);
  perform public.ops_check_tail(p_tail, v_dep, v_arr, f.id);
  update public.flights
     set tail_no = p_tail, dep_time = v_dep, arr_time = v_arr, price = p_price,
         business_price = coalesce(p_business_price, business_price, p_price * 3),
         sched_dep_time = coalesce(sched_dep_time, f.dep_time, v_dep)
   where id = f.id
  returning * into v_row;
  return v_row;
end $$;

-- 결항 처리 (예정만). 예약은 그대로 남는다 — 예약 처리는 3단계
create or replace function public.admin_cancel_flight(p_id text)
returns public.flights language plpgsql security definer set search_path = public as $$
declare v_row public.flights;
begin
  perform public.ops_require_admin();
  update public.flights set status = 'cancelled', cancelled_at = now()
   where id = p_id and status = 'scheduled'
  returning * into v_row;
  if not found then raise exception 'NOT_SCHEDULED' using errcode = 'P0001'; end if;
  delete from public.crew_assignments where flight_uid = p_id;
  return v_row;
end $$;

-- 결항 취소 → 다시 예정 (그 사이 기체가 다른 편에 배정됐으면 거절)
create or replace function public.admin_restore_flight(p_id text)
returns public.flights language plpgsql security definer set search_path = public as $$
declare f public.flights; v_row public.flights;
begin
  perform public.ops_require_admin();
  select * into f from public.flights where id = p_id;
  if not found or f.status <> 'cancelled' then raise exception 'NOT_CANCELLED' using errcode = 'P0001'; end if;
  if f.dep_time is not null and f.arr_time is not null then
    perform public.ops_check_tail(f.tail_no, f.dep_time, f.arr_time, f.id);
  end if;
  update public.flights set status = 'scheduled', cancelled_at = null where id = p_id
  returning * into v_row;
  return v_row;
end $$;

-- 삭제: 예정·결항이고 예약·요청이 하나도 없을 때만 (잘못 만든 편 정리용)
-- v4.7: 확정 예약이 없으면 삭제(취소된 예약 행은 함께 지우고 변경 기록에 건수) — migrations/20261121_delete_flight.sql
create or replace function public.admin_delete_flight(p_id text)
returns void language plpgsql security definer set search_path = public as $$
declare f public.flights; v_n int;
begin
  perform public.ops_require_admin();
  select * into f from public.flights where id = p_id;
  if not found then raise exception 'NO_FLIGHT' using errcode = 'P0001'; end if;
  if f.status not in ('scheduled', 'cancelled') then raise exception 'NOT_SCHEDULED' using errcode = 'P0001'; end if;
  if exists (select 1 from public.bookings where flight_uid = p_id and status = 'confirmed')
     or exists (select 1 from public.requests where flight_uid = p_id) then
    raise exception 'HAS_BOOKINGS' using errcode = 'P0001';
  end if;
  delete from public.bookings where flight_uid = p_id and status = 'cancelled';
  get diagnostics v_n = row_count;
  if v_n > 0 then
    insert into public.audit_log (actor, actor_label, action, target, detail)
    values (auth.uid(), public.actor_label(), 'bookings.purge', p_id, jsonb_build_object('cancelled_bookings', v_n));
  end if;
  delete from public.flights where id = p_id;
end $$;

-- 운항편별 판매 수 (이름은 주지 않음 — 탑승객 명단은 3단계)
create or replace function public.admin_flight_stats(p_from date, p_to date)
returns table (flight_uid text, booked int) language plpgsql stable security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  return query
    select b.flight_uid, count(*)::int from public.bookings b
      join public.flights f on f.id = b.flight_uid
     where b.status = 'confirmed' and f.flight_date between p_from and p_to
     group by b.flight_uid;
end $$;

-- 운영 함수는 로그인한 계정만 부를 수 있고, 안에서 운영 관리자인지 다시 확인한다
revoke execute on function public.ops_require_admin() from public, anon, authenticated;
revoke execute on function public.ops_tail_conflict(text, timestamptz, timestamptz, text) from public, anon, authenticated;
revoke execute on function public.ops_check_tail(text, timestamptz, timestamptz, text) from public, anon, authenticated;
revoke execute on function public.ops_local_time(date, time, text, int) from public, anon, authenticated;
revoke execute on function public.actor_label() from public, anon, authenticated;
revoke execute on function public.audit_row() from public, anon, authenticated;
revoke execute on function public.admin_generate_flights(date, date, text[]) from public, anon;
revoke execute on function public.admin_create_flight(text, date, text, text, time, int, text, int, int) from public, anon;
revoke execute on function public.admin_update_flight(text, text, time, int, int, int, int) from public, anon;
revoke execute on function public.admin_cancel_flight(text) from public, anon;
revoke execute on function public.admin_restore_flight(text) from public, anon;
revoke execute on function public.admin_delete_flight(text) from public, anon;
revoke execute on function public.admin_flight_stats(date, date) from public, anon;
grant execute on function public.admin_generate_flights(date, date, text[]) to authenticated;
grant execute on function public.admin_create_flight(text, date, text, text, time, int, text, int, int) to authenticated;
grant execute on function public.admin_update_flight(text, text, time, int, int, int, int) to authenticated;
grant execute on function public.admin_cancel_flight(text) to authenticated;
grant execute on function public.admin_restore_flight(text) to authenticated;
grant execute on function public.admin_delete_flight(text) to authenticated;
grant execute on function public.admin_flight_stats(date, date) to authenticated;

-- 9) 운영 관리자 시연 계정을 명단에 (계정이 있을 때만, 이미 있으면 그대로) ---------------
insert into public.admin_profiles (user_id, admin_id, display_name)
select u.id, 'admin01', '김운영' from auth.users u where u.email = 'admin01@ops.cabincare.test'
on conflict (user_id) do nothing;

-- ===================================================================
-- v4 2단계 승무원 배치 (migrations/20261119_crew_assign.sql 과 같은 내용)
-- ===================================================================

-- 1) 승무원 명단: 직급·상태·자격 기종 ------------------------------------------
alter table public.crew_profiles add column if not exists rank text not null default 'crew';
alter table public.crew_profiles add column if not exists status text not null default 'active';
alter table public.crew_profiles add column if not exists qualified_models text[] not null default '{}';
alter table public.crew_profiles drop constraint if exists crew_profiles_rank_check;
alter table public.crew_profiles add constraint crew_profiles_rank_check check (rank in ('purser', 'crew'));
alter table public.crew_profiles drop constraint if exists crew_profiles_status_check;
alter table public.crew_profiles add constraint crew_profiles_status_check check (status in ('active', 'leave', 'sick'));
-- 시연: crew01 은 사무장
update public.crew_profiles set rank = 'purser' where crew_id = 'crew01' and rank = 'crew';

drop policy if exists "admin select" on public.crew_profiles;
create policy "admin select" on public.crew_profiles for select to authenticated using (public.is_admin());
drop policy if exists "admin update" on public.crew_profiles;
create policy "admin update" on public.crew_profiles for update to authenticated using (public.is_admin()) with check (public.is_admin());
grant update (display_name, rank, status, qualified_models) on public.crew_profiles to authenticated;

-- 2) 배치 -------------------------------------------------------------------
create table if not exists public.crew_assignments (
  id         uuid primary key default gen_random_uuid(),
  flight_uid text not null references public.flights(id) on delete cascade,
  user_id    uuid not null references public.crew_profiles(user_id) on delete cascade,
  is_purser  boolean not null default false,
  zone_from  int,            -- 담당 구역 시작 열 (둘 다 비면 전체 좌석)
  zone_to    int,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (flight_uid, user_id)
);
create unique index if not exists crew_assignments_one_purser on public.crew_assignments (flight_uid) where is_purser;
create index if not exists crew_assignments_user_idx on public.crew_assignments (user_id);

create or replace function public.crew_assignments_check()
returns trigger language plpgsql security definer set search_path = public as $$
declare f public.flights; c public.crew_profiles; v_other text;
begin
  if (new.zone_from is null) <> (new.zone_to is null)
     or (new.zone_from is not null and (new.zone_from not between 1 and 99 or new.zone_to not between 1 and 99 or new.zone_from > new.zone_to)) then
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
  -- 같은 승무원이 겹치는 시간에 다른 편 (예정·운항 중)
  if f.dep_time is not null and f.arr_time is not null then
    select a.flight_uid into v_other
      from public.crew_assignments a join public.flights g on g.id = a.flight_uid
     where a.user_id = new.user_id and a.id <> new.id and g.status in ('scheduled', 'active')
       and g.dep_time < f.arr_time and g.arr_time > f.dep_time
     limit 1;
    if v_other is not null then raise exception 'CREW_OVERLAP:%', v_other using errcode = 'P0001'; end if;
  end if;
  -- 같은 편에서 구역 겹침 (구역이 없는 승무원 = 전체 좌석은 검사하지 않음)
  if new.zone_from is not null then
    select p.crew_id into v_other
      from public.crew_assignments a join public.crew_profiles p on p.user_id = a.user_id
     where a.flight_uid = new.flight_uid and a.id <> new.id and a.zone_from is not null
       and a.zone_from <= new.zone_to and new.zone_from <= a.zone_to
     limit 1;
    if v_other is not null then raise exception 'ZONE_OVERLAP:%', v_other using errcode = 'P0001'; end if;
  end if;
  new.updated_at := now();
  return new;
end $$;
drop trigger if exists crew_assignments_check on public.crew_assignments;
create trigger crew_assignments_check before insert or update on public.crew_assignments
  for each row execute function public.crew_assignments_check();

alter table public.crew_assignments enable row level security;
drop policy if exists "admin all" on public.crew_assignments;
create policy "admin all" on public.crew_assignments for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists "own select" on public.crew_assignments;
create policy "own select" on public.crew_assignments for select to authenticated using (user_id = auth.uid());
revoke all on public.crew_assignments from anon, authenticated;
grant select, insert, delete on public.crew_assignments to authenticated;
grant update (is_purser, zone_from, zone_to) on public.crew_assignments to authenticated;

-- 승무원 편성 한 번에 저장 (v4.5)
-- p_crew: [{"user_id": "...", "is_purser": true, "zone_from": 4, "zone_to": 24}, …] = 이 편의 최종 편성 전체
-- 목록에 없는 배치는 빼고, 있는 것은 고치거나 더한다. 한 거래(transaction)라 중간에 실패하면 아무것도 바뀌지 않음.
create or replace function public.admin_save_flight_crew(p_flight_uid text, p_crew jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare e jsonb; v_uid uuid; v_from int; v_to int; v_n int := 0; v_before jsonb; v_after jsonb;
begin
  perform public.ops_require_admin();
  if not exists (select 1 from public.flights where id = p_flight_uid) then
    raise exception 'NO_FLIGHT' using errcode = 'P0001';
  end if;
  if jsonb_typeof(p_crew) is distinct from 'array' then raise exception 'BAD_CREW' using errcode = 'P0001'; end if;
  if (select count(*) from jsonb_array_elements(p_crew) x where coalesce((x ->> 'is_purser')::boolean, false)) > 1 then
    raise exception 'ONE_PURSER' using errcode = 'P0001';
  end if;
  if (select count(distinct x ->> 'user_id') from jsonb_array_elements(p_crew) x) <> jsonb_array_length(p_crew) then
    raise exception 'ALREADY_ASSIGNED' using errcode = 'P0001';
  end if;

  select coalesce(jsonb_agg(jsonb_build_object('crew', p.crew_id, 'purser', a.is_purser, 'from', a.zone_from, 'to', a.zone_to) order by p.crew_id), '[]')
    into v_before
    from public.crew_assignments a join public.crew_profiles p on p.user_id = a.user_id where a.flight_uid = p_flight_uid;

  perform set_config('cabin.crew_bulk', '1', true); -- 줄마다 변경 기록을 남기지 않고 아래에서 한 줄로
  delete from public.crew_assignments
   where flight_uid = p_flight_uid
     and user_id::text not in (select x ->> 'user_id' from jsonb_array_elements(p_crew) x);
  -- 남는 배치의 구역·사무장을 먼저 비운다 → 최종 구역끼리만 겹침 검사
  update public.crew_assignments set zone_from = null, zone_to = null, is_purser = false
   where flight_uid = p_flight_uid and (zone_from is not null or is_purser);
  for e in select * from jsonb_array_elements(p_crew) loop
    v_uid := (e ->> 'user_id')::uuid;
    v_from := (e ->> 'zone_from')::int;
    v_to := (e ->> 'zone_to')::int;
    update public.crew_assignments set zone_from = v_from, zone_to = v_to, is_purser = coalesce((e ->> 'is_purser')::boolean, false)
     where flight_uid = p_flight_uid and user_id = v_uid;
    if not found then
      insert into public.crew_assignments (flight_uid, user_id, is_purser, zone_from, zone_to)
      values (p_flight_uid, v_uid, coalesce((e ->> 'is_purser')::boolean, false), v_from, v_to);
    end if;
    v_n := v_n + 1;
  end loop;
  perform set_config('cabin.crew_bulk', '', true);

  select coalesce(jsonb_agg(jsonb_build_object('crew', p.crew_id, 'purser', a.is_purser, 'from', a.zone_from, 'to', a.zone_to) order by p.crew_id), '[]')
    into v_after
    from public.crew_assignments a join public.crew_profiles p on p.user_id = a.user_id where a.flight_uid = p_flight_uid;
  if v_before is distinct from v_after then
    insert into public.audit_log (actor, actor_label, action, target, detail)
    values (auth.uid(), public.actor_label(), 'crew_assignments.save', p_flight_uid,
            jsonb_build_object('before', v_before, 'after', v_after));
  end if;
  return v_n;
end $$;
revoke all on function public.admin_save_flight_crew(text, jsonb) from public, anon;
grant execute on function public.admin_save_flight_crew(text, jsonb) to authenticated;

-- 사무장 정하기: 같은 편의 다른 사무장은 해제하고 이 승무원을 사무장으로 (한 번에)
create or replace function public.admin_set_purser(p_flight_uid text, p_user_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  update public.crew_assignments set is_purser = false where flight_uid = p_flight_uid and is_purser and user_id <> p_user_id;
  update public.crew_assignments set is_purser = true where flight_uid = p_flight_uid and user_id = p_user_id;
  if not found then raise exception 'NO_ASSIGNMENT' using errcode = 'P0001'; end if;
end $$;

-- 3) 승무원 앱: 내 배치 (어제 ~ 7일 뒤, 한국 날짜 기준) -----------------------------
create or replace function public.my_assignments()
returns table (
  assignment_id uuid, flight_uid text, flight_no text, flight_date date, tail_no text, status text,
  origin text, destination text, dep_time timestamptz, arr_time timestamptz,
  is_purser boolean, zone_from int, zone_to int, purser_name text, purser_crew_id text)
language sql stable security definer set search_path = public as $$
  select a.id, f.id, f.flight_no, f.flight_date, f.tail_no, f.status,
         f.origin, f.destination, f.dep_time, f.arr_time,
         a.is_purser, a.zone_from, a.zone_to, p.display_name, p.crew_id
    from public.crew_assignments a
    join public.flights f on f.id = a.flight_uid
    left join public.crew_assignments pa on pa.flight_uid = a.flight_uid and pa.is_purser
    left join public.crew_profiles p on p.user_id = pa.user_id
   where a.user_id = auth.uid()
     and f.flight_date between (now() at time zone 'Asia/Seoul')::date - 1 and (now() at time zone 'Asia/Seoul')::date + 7
   order by f.dep_time nulls last, f.id
$$;
revoke execute on function public.my_assignments() from public, anon;
grant execute on function public.my_assignments() to authenticated;

-- 4) 경고 (막지 않고 알려 주기) ------------------------------------------------------
create or replace function public.admin_crew_warnings(p_from date, p_to date)
returns table (kind text, crew_id text, display_name text, flight_uid text, detail text)
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  return query
  with af as (   -- 기간 앞뒤 하루를 더해 연결 시간도 볼 수 있게
    select a.user_id, p.crew_id, p.display_name, p.status as crew_status, p.qualified_models,
           f.id as fid, f.flight_no, f.flight_date, f.dep_time, f.arr_time, f.status, ac.model
      from public.crew_assignments a
      join public.crew_profiles p on p.user_id = a.user_id
      join public.flights f on f.id = a.flight_uid
      left join public.aircraft ac on ac.tail_no = f.tail_no
     where f.status <> 'cancelled' and f.flight_date between p_from - 1 and p_to + 1
  ), seq as (
    select af.*, lag(af.arr_time) over (partition by af.user_id order by af.dep_time) as prev_arr,
           lag(af.flight_no) over (partition by af.user_id order by af.dep_time) as prev_no
      from af where af.dep_time is not null
  )
  -- 앞 편과 연결 45분 미만
  select 'connection'::text, s.crew_id, s.display_name, s.fid,
         format('%s 다음 연결 %s분 (45분 미만)', s.prev_no, (extract(epoch from s.dep_time - s.prev_arr) / 60)::int)
    from seq s
   where s.prev_arr is not null and s.dep_time - s.prev_arr < interval '45 minutes'
     and s.flight_date between p_from and p_to
  union all
  -- 하루(한국 날짜) 비행 8시간 초과
  select 'daily', d.crew_id, d.display_name, null,
         format('%s 비행 %s시간 %s분 (8시간 초과)', to_char(d.day, 'MM/DD'), d.mins / 60, d.mins % 60)
    from (select af.crew_id, af.display_name, (af.dep_time at time zone 'Asia/Seoul')::date as day,
                 (sum(extract(epoch from af.arr_time - af.dep_time)) / 60)::int as mins
            from af where af.dep_time is not null and af.arr_time is not null
           group by 1, 2, 3) d
   where d.mins > 480 and d.day between p_from and p_to
  union all
  -- 월 비행 90시간 초과 (기간에 걸친 달 전체)
  select 'monthly', m.crew_id, m.display_name, null,
         format('%s월 비행 %s시간 (90시간 초과)', extract(month from m.mon)::int, m.mins / 60)
    from (select p.crew_id, p.display_name, date_trunc('month', f.flight_date)::date as mon,
                 (sum(extract(epoch from f.arr_time - f.dep_time)) / 60)::int as mins
            from public.crew_assignments a
            join public.crew_profiles p on p.user_id = a.user_id
            join public.flights f on f.id = a.flight_uid
           where f.status <> 'cancelled' and f.dep_time is not null and f.arr_time is not null
             and f.flight_date between date_trunc('month', p_from)::date and (date_trunc('month', p_to) + interval '1 month - 1 day')::date
           group by 1, 2, 3) m
   where m.mins > 5400
  union all
  -- 자격 없는 기종
  select 'qualification', af.crew_id, af.display_name, af.fid, format('자격 없는 기종 %s', af.model)
    from af
   where af.model is not null and cardinality(af.qualified_models) > 0 and not (af.model = any (af.qualified_models))
     and af.flight_date between p_from and p_to and af.status in ('scheduled', 'active')
  union all
  -- 휴가·병가 중인데 예정된 배치가 남음
  select 'leave', af.crew_id, af.display_name, af.fid,
         case af.crew_status when 'leave' then '휴가 중 배치' else '병가 중 배치' end
    from af
   where af.crew_status <> 'active' and af.status = 'scheduled' and af.flight_date between p_from and p_to
  union all
  -- 배치는 있는데 사무장이 없음
  select 'no_purser', null, null, f.id, '사무장 없음'
    from public.flights f
   where f.status in ('scheduled', 'active') and f.flight_date between p_from and p_to
     and exists (select 1 from public.crew_assignments a where a.flight_uid = f.id)
     and not exists (select 1 from public.crew_assignments a where a.flight_uid = f.id and a.is_purser);
end $$;

revoke execute on function public.crew_assignments_check() from public, anon, authenticated;
revoke execute on function public.admin_set_purser(text, uuid) from public, anon;
revoke execute on function public.admin_crew_warnings(date, date) from public, anon;
grant execute on function public.admin_set_purser(text, uuid) to authenticated;
grant execute on function public.admin_crew_warnings(date, date) to authenticated;

-- 5) 비행 시작·종료: 사무장이 배치된 편은 그 사무장 또는 운영 관리자만 (start_flight·end_flight가 부름)
create or replace function public.ops_check_purser(p_flight_uid text)
returns void language plpgsql stable security definer set search_path = public as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null or public.is_admin() then return; end if;
  if not exists (select 1 from public.crew_profiles where user_id = v_uid) then return; end if;
  if exists (select 1 from public.crew_assignments where flight_uid = p_flight_uid and is_purser)
     and not exists (select 1 from public.crew_assignments where flight_uid = p_flight_uid and is_purser and user_id = v_uid) then
    raise exception 'PURSER_ONLY' using errcode = 'P0001';
  end if;
end $$;
revoke execute on function public.ops_check_purser(text) from public, anon, authenticated;

-- 6) 변경 기록: 배치·명단
drop trigger if exists audit_crew_assignments on public.crew_assignments;
create trigger audit_crew_assignments after insert or update or delete on public.crew_assignments
  for each row execute function public.audit_row();
drop trigger if exists audit_crew_profiles on public.crew_profiles;
create trigger audit_crew_profiles after update on public.crew_profiles
  for each row execute function public.audit_row();

-- ===================================================================
-- v4 3단계 예매 현황·결항 예약 변경 (migrations/20261119_bookings_ops.sql 과 같은 내용)
-- ===================================================================

-- 4) 결항 예약 → 다른 편으로 변경 -------------------------------------------------------
--    내 확정 예약이고, 지금 편이 결항, 새 편은 같은 출발·도착의 아직 출발 전 예정 편, 빈 좌석
create or replace function public.rebook_ticket(p_id uuid, p_flight_uid text, p_seat text)
returns public.bookings language plpgsql security definer set search_path = public as $$
declare b public.bookings; f_old public.flights; f_new public.flights; v_row public.bookings; v_kind text;
begin
  if auth.uid() is null then raise exception 'LOGIN_REQUIRED' using errcode = 'P0001'; end if;
  select * into b from public.bookings where id = p_id and user_id = auth.uid() and status = 'confirmed';
  if not found then raise exception 'NOT_REBOOKABLE' using errcode = 'P0001'; end if;
  select * into f_old from public.flights where id = b.flight_uid;
  if f_old.status = 'cancelled' then
    v_kind := 'cancel';
  elsif f_old.status = 'scheduled' and (f_old.dep_time is null or f_old.dep_time > now()) then
    v_kind := 'change';   -- 승객이 스스로 바꿈 (출발 전까지)
  else
    raise exception 'NOT_REBOOKABLE' using errcode = 'P0001';
  end if;
  select * into f_new from public.flights where id = p_flight_uid;
  if not found or f_new.status <> 'scheduled' or f_new.id = f_old.id
     or f_new.origin is distinct from f_old.origin or f_new.destination is distinct from f_old.destination
     or (f_new.dep_time is not null and f_new.dep_time <= now()) then
    raise exception 'BAD_REBOOK_FLIGHT' using errcode = 'P0001';
  end if;
  p_seat := upper(regexp_replace(coalesce(p_seat, ''), '\s', '', 'g'));
  if not public.valid_seat(p_seat) then raise exception 'BAD_SEAT' using errcode = 'P0001'; end if;
  -- 좌석 등급은 그대로 (값이 다른 등급으로 공짜로 옮기지 않음, v4.9)
  if public.seat_cabin(p_seat) <> public.seat_cabin(b.seat) then raise exception 'CABIN_MISMATCH' using errcode = 'P0001'; end if;
  begin
    update public.bookings
       set flight_uid = f_new.id, seat = p_seat, rebooked_from = f_old.id, rebooked_at = now(), rebook_kind = v_kind
     where id = b.id
    returning * into v_row;
  exception when unique_violation then
    raise exception 'SEAT_TAKEN' using errcode = 'P0001';
  end;
  return v_row;
end $$;
revoke execute on function public.rebook_ticket(uuid, text, text) from public, anon;
grant execute on function public.rebook_ticket(uuid, text, text) to authenticated;

-- v4.7 티켓 숨기기 (지난·취소·결항 티켓만) ---------------------------------------------------------------------------
create or replace function public.hide_ticket(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare b public.bookings; f public.flights;
begin
  if auth.uid() is null then raise exception 'LOGIN_REQUIRED' using errcode = 'P0001'; end if;
  select * into b from public.bookings where id = p_id and user_id = auth.uid();
  if not found then raise exception 'CANNOT_HIDE' using errcode = 'P0001'; end if;
  select * into f from public.flights where id = b.flight_uid;
  -- 숨길 수 있는 것: 취소한 예약, 또는 (결항이 아닌) 종료·지난 여행
  if not (b.status = 'cancelled'
          or (f.status <> 'cancelled'
              and (f.status = 'closed'
                   or coalesce(f.arr_time, (f.flight_date + 1)::timestamp at time zone 'Asia/Seoul') < now()))) then
    raise exception 'CANNOT_HIDE' using errcode = 'P0001';
  end if;
  update public.bookings set hidden_at = now() where id = b.id and hidden_at is null;
end $$;
revoke execute on function public.hide_ticket(uuid) from public, anon;
grant execute on function public.hide_ticket(uuid) to authenticated;

-- 5) 운영 페이지: 예매 현황 -------------------------------------------------------------
-- 편 하나의 요약 (이름 없음 → 열람 기록 남기지 않음)
create or replace function public.admin_booking_summary(p_flight_uid text)
returns table (confirmed int, cancelled int, revenue bigint, pending int, rebooked_in int)
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  return query
    select count(*) filter (where b.status = 'confirmed')::int,
           count(*) filter (where b.status = 'cancelled')::int,
           coalesce(sum(b.price) filter (where b.status = 'confirmed'), 0)::bigint,
           (count(*) filter (where b.status = 'confirmed' and f.status = 'cancelled'))::int,
           count(*) filter (where b.status = 'confirmed' and b.rebooked_from is not null)::int
      from public.flights f left join public.bookings b on b.flight_uid = f.id
     where f.id = p_flight_uid;
end $$;

-- 결항편에 남은 확정 예약 (처리 대기)
create or replace function public.admin_cancelled_pending()
returns table (flight_uid text, flight_no text, flight_date date, pending int)
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  return query
    select f.id, f.flight_no, f.flight_date, count(*)::int
      from public.flights f join public.bookings b on b.flight_uid = f.id and b.status = 'confirmed'
     where f.status = 'cancelled'
     group by f.id, f.flight_no, f.flight_date
     order by f.flight_date, f.flight_no;
end $$;

-- 탑승객 명단 (개인정보, v4.5부터 열람 기록 없음) — 이 편에서 다른 편으로 옮겨 간 예약도 함께(상태 '변경됨')
create or replace function public.admin_passenger_list(p_flight_uid text)
returns table (seat text, passenger_name text, pnr text, status text, created_at timestamptz,
               cancelled_at timestamptz, rebooked_from text, rebooked_to text, price int)
language plpgsql security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  if not exists (select 1 from public.flights where id = p_flight_uid) then
    raise exception 'NO_FLIGHT' using errcode = 'P0001';
  end if;
  return query
    select b.seat, b.passenger_name, b.pnr, b.status, b.created_at, b.cancelled_at, b.rebooked_from, null::text, b.price
      from public.bookings b where b.flight_uid = p_flight_uid
    union all
    select b.seat, b.passenger_name, b.pnr, 'rebooked', b.created_at, null, null, b.flight_uid, b.price
      from public.bookings b where b.rebooked_from = p_flight_uid and b.flight_uid <> p_flight_uid
    order by 1;
end $$;

revoke execute on function public.admin_booking_summary(text) from public, anon;
revoke execute on function public.admin_cancelled_pending() from public, anon;
revoke execute on function public.admin_passenger_list(text) from public, anon;
grant execute on function public.admin_booking_summary(text) to authenticated;
grant execute on function public.admin_cancelled_pending() to authenticated;
grant execute on function public.admin_passenger_list(text) to authenticated;

-- ===================================================================
-- v4 5단계 메뉴·서비스 제공 여부 (migrations/20261119_catalog_status.sql 과 같은 내용)
-- ===================================================================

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

drop trigger if exists audit_catalog_status on public.catalog_status;
create trigger audit_catalog_status after insert or update or delete on public.catalog_status
  for each row execute function public.audit_row();

-- 직원 목록 (v4.6, UI_SPEC 6.13) ---------------------------------------------------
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
declare v_n int; v_list text;
begin
  perform public.ops_require_admin();
  if public.staff_kind(p_user_id) is null then raise exception 'NOT_STAFF' using errcode = 'P0001'; end if;
  if p_user_id = auth.uid() then raise exception 'SELF' using errcode = 'P0001'; end if;
  if p_locked then
    if public.staff_is_last_admin(p_user_id) then raise exception 'LAST_ADMIN' using errcode = 'P0001'; end if;
    select count(*), string_agg(f.flight_no || ' ' || to_char(f.flight_date, 'FMMM/FMDD'), ', ' order by f.flight_date, f.dep_time)
      into v_n, v_list
      from public.crew_assignments a join public.flights f on f.id = a.flight_uid
     where a.user_id = p_user_id
       and (f.status = 'active'
            or (f.status = 'scheduled'
                and coalesce(f.arr_time, (f.flight_date + 1)::timestamp at time zone 'Asia/Seoul') > now()));
    if v_n > 0 then raise exception 'HAS_ASSIGNMENTS:%:%', v_n, v_list using errcode = 'P0001'; end if;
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

-- ===================================================================
-- v4.8 승무원 앱 편성 명단 · 회원 관리 (migrations/20261121_members.sql 과 같은 내용)
-- ===================================================================

-- 3) 승무원 앱: 이 편에 배치된 승무원 전부 (로그인 여부와 상관없이, 배치 현황 화면) ------------
create or replace function public.flight_crew_roster(p_flight_uid text)
returns table (user_id uuid, crew_id text, display_name text, is_purser boolean, zone_from int, zone_to int)
language plpgsql stable security definer set search_path = public as $$
begin
  if not (exists (select 1 from public.crew_profiles where crew_profiles.user_id = auth.uid()) or public.is_admin()) then
    raise exception 'CREW_ONLY' using errcode = 'P0001';
  end if;
  return query
    select a.user_id, p.crew_id, p.display_name, a.is_purser, a.zone_from, a.zone_to
      from public.crew_assignments a join public.crew_profiles p on p.user_id = a.user_id
     where a.flight_uid = p_flight_uid
     order by a.is_purser desc, a.zone_from nulls first, p.crew_id;
end $$;
revoke execute on function public.flight_crew_roster(text) from public, anon;
grant execute on function public.flight_crew_roster(text) to authenticated;

-- 4) 회원(승객) 관리 — 운영 관리자만 ------------------------------------------------------
-- 회원 = 로그인 계정 중 승무원·운영 관리자 명단에 없는 것
create or replace function public.member_check(p_user_id uuid)
returns void language plpgsql stable security definer set search_path = public as $$
begin
  if not exists (select 1 from auth.users where id = p_user_id)
     or exists (select 1 from public.crew_profiles where user_id = p_user_id)
     or exists (select 1 from public.admin_profiles where user_id = p_user_id) then
    raise exception 'NOT_MEMBER' using errcode = 'P0001';
  end if;
end $$;
revoke all on function public.member_check(uuid) from public, anon, authenticated;

create or replace function public.admin_member_list()
returns table (user_id uuid, email text, name text, created_at timestamptz, last_sign_in_at timestamptz,
               bookings int, upcoming int, cancelled int, requests int, last_booking_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  return query
    select u.id, u.email::text, coalesce(u.raw_user_meta_data->>'name', '')::text, u.created_at, u.last_sign_in_at,
           (select count(*)::int from public.bookings b where b.user_id = u.id),
           (select count(*)::int from public.bookings b join public.flights f on f.id = b.flight_uid
             where b.user_id = u.id and b.status = 'confirmed' and f.status in ('scheduled', 'active')),
           (select count(*)::int from public.bookings b where b.user_id = u.id and b.status = 'cancelled'),
           (select count(*)::int from public.requests r join public.bookings b on b.id = r.booking_id where b.user_id = u.id),
           (select max(b.created_at) from public.bookings b where b.user_id = u.id)
      from auth.users u
     where not exists (select 1 from public.crew_profiles c where c.user_id = u.id)
       and not exists (select 1 from public.admin_profiles a where a.user_id = u.id)
     order by u.created_at desc;
end $$;

-- 한 회원의 모든 예약·요청 (숨긴 티켓 포함)
create or replace function public.admin_member_detail(p_user_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v jsonb;
begin
  perform public.ops_require_admin();
  perform public.member_check(p_user_id);
  select jsonb_build_object(
    'member', (select jsonb_build_object('user_id', u.id, 'email', u.email, 'name', coalesce(u.raw_user_meta_data->>'name', ''),
                                         'created_at', u.created_at, 'last_sign_in_at', u.last_sign_in_at)
                 from auth.users u where u.id = p_user_id),
    'bookings', coalesce((select jsonb_agg(jsonb_build_object(
        'id', b.id, 'pnr', b.pnr, 'flight_uid', b.flight_uid, 'flight_no', f.flight_no, 'flight_date', f.flight_date,
        'origin', f.origin, 'destination', f.destination, 'dep_time', f.dep_time, 'arr_time', f.arr_time,
        'sched_dep_time', f.sched_dep_time, 'flight_status', f.status, 'seat', b.seat, 'passenger_name', b.passenger_name,
        'price', b.price, 'status', b.status, 'created_at', b.created_at, 'cancelled_at', b.cancelled_at,
        'rebooked_from', b.rebooked_from, 'rebook_kind', b.rebook_kind, 'rebooked_at', b.rebooked_at, 'hidden_at', b.hidden_at)
        order by b.created_at desc)
      from public.bookings b join public.flights f on f.id = b.flight_uid where b.user_id = p_user_id), '[]'::jsonb),
    'requests', coalesce((select jsonb_agg(jsonb_build_object(
        'id', r.id, 'created_at', r.created_at, 'updated_at', r.updated_at, 'status', r.status, 'flight_uid', r.flight_uid,
        'seat', r.seat, 'category', r.category, 'category_label', r.category_label, 'item', r.item, 'quantity', r.quantity,
        'meal', r.meal, 'items', r.items, 'note', r.note, 'handled_by', r.handled_by, 'pnr', b.pnr)
        order by r.created_at desc)
      from public.requests r join public.bookings b on b.id = r.booking_id where b.user_id = p_user_id), '[]'::jsonb)
  ) into v;
  return v;
end $$;

-- 운영 페이지에서 회원을 만든 뒤(따로 연 연결로 가입) 기록만 남김
create or replace function public.admin_note_member_created(p_user_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  perform public.member_check(p_user_id);
  insert into public.audit_log (actor, actor_label, action, target, detail)
  select auth.uid(), public.actor_label(), 'member.create', u.email, jsonb_build_object('name', u.raw_user_meta_data->>'name')
    from auth.users u where u.id = p_user_id;
end $$;

-- 비밀번호 초기화 (고객 앱 규칙: 6자 이상). 비밀번호는 암호화돼 저장되므로 '보기'는 없음
create or replace function public.admin_set_member_password(p_user_id uuid, p_password text)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  perform public.member_check(p_user_id);
  if p_password is null or char_length(p_password) < 6 or char_length(p_password) > 72 then
    raise exception 'WEAK_PASSWORD' using errcode = 'P0001';
  end if;
  update auth.users set encrypted_password = extensions.crypt(p_password, extensions.gen_salt('bf')), updated_at = now()
   where id = p_user_id;
  perform public.staff_end_sessions(p_user_id);
  insert into public.audit_log (actor, actor_label, action, target, detail)
  select auth.uid(), public.actor_label(), 'member.password', u.email, null from auth.users u where u.id = p_user_id;
end $$;

-- 삭제: 계정과 예약이 함께 지워짐(예약 → 계정 cascade). 기내 요청 기록은 남고 예약 연결만 끊김
create or replace function public.admin_delete_member(p_user_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_email text; v_n int;
begin
  perform public.ops_require_admin();
  perform public.member_check(p_user_id);
  select email into v_email from auth.users where id = p_user_id;
  select count(*) into v_n from public.bookings where user_id = p_user_id;
  insert into public.audit_log (actor, actor_label, action, target, detail)
  values (auth.uid(), public.actor_label(), 'member.delete', v_email, jsonb_build_object('bookings', v_n));
  delete from auth.users where id = p_user_id;
end $$;

revoke all on function public.admin_member_list() from public, anon;
revoke all on function public.admin_member_detail(uuid) from public, anon;
revoke all on function public.admin_note_member_created(uuid) from public, anon;
revoke all on function public.admin_set_member_password(uuid, text) from public, anon;
revoke all on function public.admin_delete_member(uuid) from public, anon;
grant execute on function public.admin_member_list() to authenticated;
grant execute on function public.admin_member_detail(uuid) to authenticated;
grant execute on function public.admin_note_member_created(uuid) to authenticated;
grant execute on function public.admin_set_member_password(uuid, text) to authenticated;
grant execute on function public.admin_delete_member(uuid) to authenticated;

-- ===================================================================
-- v4.9 좌석 등급·비즈니스 가격·매출·요청 처리자·직원 상세 (migrations/20261122_business_staff.sql 과 같은 내용)
-- ===================================================================

-- 1) 좌석 등급: (시연 브랜치) 1~15열 비즈니스(일등석·프레스티지), 나머지 일반석 (packages/cabin_core cabin_layout.dart 와 같음) ---------
create or replace function public.seat_cabin(s text)
returns text language sql immutable as $$
  select case when s ~ '^([1-9]|1[0-5])[A-Z]$' then 'business' else 'economy' end
$$;
grant execute on function public.seat_cabin(text) to anon, authenticated;

-- 2) 비즈니스석 가격 칸 (일반석 = 기존 price). 비어 있던 것은 일반석의 3배(천 원 단위)로 채움 --------------
alter table public.routes  add column if not exists business_price int check (business_price >= 0);
alter table public.flights add column if not exists business_price int check (business_price >= 0);
update public.routes  set business_price = round(price * 3 / 1000.0) * 1000 where business_price is null;
update public.flights set business_price = round(coalesce(price, 0) * 3 / 1000.0) * 1000 where business_price is null and price is not null;

-- 5) 매출 (대시보드) — 확정 예약 금액, 구매한 날(한국 날짜) 기준, 점검용 편(ZZ…) 제외 --------------
create or replace function public.admin_sales(p_from date, p_to date)
returns table (day date, cabin text, tickets int, revenue bigint)
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  return query
    select (b.created_at at time zone 'Asia/Seoul')::date, public.seat_cabin(b.seat), count(*)::int, sum(b.price)::bigint
      from public.bookings b
     where b.status = 'confirmed' and b.flight_uid not like 'ZZ%'
       and (b.created_at at time zone 'Asia/Seoul')::date between p_from and p_to
     group by 1, 2 order by 1, 2;
end $$;

create or replace function public.admin_sales_total()
returns table (tickets int, revenue bigint, business bigint, economy bigint, cancelled int)
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.ops_require_admin();
  return query
    select count(*) filter (where b.status = 'confirmed')::int,
           coalesce(sum(b.price) filter (where b.status = 'confirmed'), 0)::bigint,
           coalesce(sum(b.price) filter (where b.status = 'confirmed' and public.seat_cabin(b.seat) = 'business'), 0)::bigint,
           coalesce(sum(b.price) filter (where b.status = 'confirmed' and public.seat_cabin(b.seat) = 'economy'), 0)::bigint,
           count(*) filter (where b.status = 'cancelled')::int
      from public.bookings b where b.flight_uid not like 'ZZ%';
end $$;
revoke all on function public.admin_sales(date, date) from public, anon;
revoke all on function public.admin_sales_total() from public, anon;
grant execute on function public.admin_sales(date, date) to authenticated;
grant execute on function public.admin_sales_total() to authenticated;

-- 6) 요청을 처리한 승무원 계정 기록 (예전엔 이름 글자만 남음) ---------------------------------
--    로그인한 승무원이 상태를 바꾸면 그 계정 id를 남긴다. 예전 요청은 이름(handled_by)으로 맞춰 본다
alter table public.requests add column if not exists handled_uid uuid;
create or replace function public.requests_mark_handler()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status is distinct from old.status and auth.uid() is not null
     and exists (select 1 from public.crew_profiles where user_id = auth.uid()) then
    new.handled_uid := auth.uid();
  end if;
  return new;
end $$;
drop trigger if exists requests_mark_handler on public.requests;
create trigger requests_mark_handler before update on public.requests
  for each row execute function public.requests_mark_handler();

-- 7) 직원 상세: 계정 + (승무원) 비행·요청 처리 기록 + (관리자) 최근 변경 ------------------------
create or replace function public.admin_staff_detail(p_user_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_kind text; v_name text; v jsonb;
begin
  perform public.ops_require_admin();
  v_kind := public.staff_kind(p_user_id);
  if v_kind is null then raise exception 'NOT_STAFF' using errcode = 'P0001'; end if;
  v_name := coalesce((select display_name from public.crew_profiles where user_id = p_user_id),
                     (select display_name from public.admin_profiles where user_id = p_user_id));
  with mine as (   -- 이 사람이 처리한 요청: 계정 id로, 예전 요청은 이름으로
    select r.* from public.requests r
     where r.handled_uid = p_user_id
        or (v_kind = 'crew' and r.handled_uid is null and r.handled_by = v_name)
  )
  select jsonb_build_object(
    'profile', (select to_jsonb(s) from public.admin_staff_list() s where s.user_id = p_user_id),
    'flights', coalesce((select jsonb_agg(jsonb_build_object(
        'flight_uid', f.id, 'flight_no', f.flight_no, 'flight_date', f.flight_date, 'tail_no', f.tail_no,
        'origin', f.origin, 'destination', f.destination, 'dep_time', f.dep_time, 'arr_time', f.arr_time, 'status', f.status,
        'is_purser', a.is_purser, 'zone_from', a.zone_from, 'zone_to', a.zone_to,
        'done', (select count(*) from mine m where m.flight_uid = f.id and m.status = 'done'),
        'flight_requests', (select count(*) from public.requests r where r.flight_uid = f.id))
        order by f.dep_time desc nulls last)
      from public.crew_assignments a join public.flights f on f.id = a.flight_uid where a.user_id = p_user_id), '[]'::jsonb),
    'requests', coalesce((select jsonb_agg(jsonb_build_object(
        'id', m.id, 'flight_uid', m.flight_uid, 'seat', m.seat, 'category', m.category, 'category_label', m.category_label,
        'item', m.item, 'quantity', m.quantity, 'meal', m.meal, 'items', m.items, 'note', m.note, 'status', m.status,
        'created_at', m.created_at, 'updated_at', m.updated_at) order by m.created_at desc)
      from (select * from mine order by created_at desc limit 500) m), '[]'::jsonb),
    'audit', coalesce((select jsonb_agg(jsonb_build_object('at', l.at, 'action', l.action, 'target', l.target) order by l.at desc)
      from (select * from public.audit_log where actor = p_user_id order by at desc limit 30) l), '[]'::jsonb)
  ) into v;
  return v;
end $$;
revoke all on function public.admin_staff_detail(uuid) from public, anon;
grant execute on function public.admin_staff_detail(uuid) to authenticated;

-- ===================================================================
-- v4.11 승무원 사번·증명사진 (migrations/20261123_photo_empno.sql 과 같은 내용 — 앞의 admin_staff_list·flight_crew_roster를 바꿈)
-- ===================================================================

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

-- ============================================================================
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

