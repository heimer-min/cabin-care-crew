-- CABIN CARE v3.0 · 운항 스케줄 + 예약(티켓) + 티켓으로 요청
-- Supabase 대시보드 → SQL Editor → New query 에 전체를 붙여넣고 Run.
-- 기존 데이터는 지우지 않습니다. 여러 번 실행해도 안전합니다.
-- (20261118_multi_items.sql 을 먼저 실행한 DB 기준)
--
-- 바뀌는 것
--   1) flights: 상태에 scheduled(예정) 추가 + 스케줄 칸(origin·destination·dep_time·arr_time·price)
--      → 미리 등록한 운항편을 고객 앱에서 팔고, 승무원이 같은 편명·날짜로 '비행 시작'하면 운항 중이 됨
--   2) bookings(예약·티켓) 새 테이블 — 같은 운항편의 같은 좌석은 한 번만, 본인 예약만 조회
--   3) book_ticket · cancel_ticket · taken_seats 함수
--   4) requests.booking_id · passenger_name: 티켓으로 보낸 요청은 서버가 예약을 확인하고
--      운항편·기체·좌석·탑승객 이름을 예약 값으로 채움 (앱이 좌석을 바꿔 보내도 소용없음)
--   5) start_flight: 예정(scheduled)·종료(closed) 운항편을 시작하면 시작 시각을 새로

-- 1) 운항편 = 스케줄 ------------------------------------------------------
alter table public.flights drop constraint if exists flights_status_check;
alter table public.flights add constraint flights_status_check check (status in ('scheduled', 'active', 'closed'));
alter table public.flights add column if not exists origin      text;
alter table public.flights add column if not exists destination text;
alter table public.flights add column if not exists dep_time    timestamptz;
alter table public.flights add column if not exists arr_time    timestamptz;
alter table public.flights add column if not exists price       int;
alter table public.flights drop constraint if exists flights_schedule_check;
alter table public.flights add constraint flights_schedule_check check (
  (origin is null or origin ~ '^[A-Z]{3}$') and (destination is null or destination ~ '^[A-Z]{3}$')
  and (price is null or price >= 0) and (dep_time is null or arr_time is null or arr_time > dep_time));
create index if not exists flights_date_idx on public.flights (flight_date, dep_time);

-- 2) 좌석 번호 검사 — 시연용 좌석 배치(packages/cabin_core/lib/models/cabin_layout.dart의 demoCabin)와 같아야 함
--    비즈니스 1–6열 A·C·D·F·H·K / 일반석 10–48열(13열 없음) A–K(I 없음)
create or replace function public.valid_seat(s text)
returns boolean language sql immutable as $$
  select coalesce(
    s ~ '^[1-6][ACDFHK]$'
    or (s ~ '^(1[0-9]|[23][0-9]|4[0-8])[A-HJK]$' and s !~ '^13'), false)
$$;

-- 3) 예약(티켓) ------------------------------------------------------------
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
  cancelled_at   timestamptz
);
-- 같은 운항편의 같은 좌석은 한 번만 (취소된 예약은 제외)
create unique index if not exists bookings_one_seat on public.bookings (flight_uid, seat) where status = 'confirmed';
create index if not exists bookings_user_idx on public.bookings (user_id, created_at desc);

alter table public.bookings enable row level security;
drop policy if exists "own select" on public.bookings;
create policy "own select" on public.bookings for select to authenticated using (user_id = auth.uid());
revoke all on public.bookings from anon, authenticated;
grant select on public.bookings to authenticated;   -- 추가·변경은 아래 함수로만

-- 티켓 사기: 로그인 필요, 예정·운항 중 운항편, 빈 좌석
create or replace function public.book_ticket(p_flight_uid text, p_seat text, p_name text)
returns public.bookings language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  f public.flights;
  v_row public.bookings;
  v_pnr text;
  chars constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';   -- 헷갈리는 I·O·0·1 제외
begin
  if v_uid is null then raise exception 'LOGIN_REQUIRED' using errcode = 'P0001'; end if;
  p_seat := upper(regexp_replace(coalesce(p_seat, ''), '\s', '', 'g'));
  p_name := btrim(coalesce(p_name, ''));
  if char_length(p_name) not between 1 and 40 then raise exception 'BAD_NAME' using errcode = 'P0001'; end if;
  if not public.valid_seat(p_seat) then raise exception 'BAD_SEAT' using errcode = 'P0001'; end if;
  select * into f from public.flights where id = p_flight_uid;
  if not found or f.status = 'closed' then raise exception 'FLIGHT_NOT_OPEN' using errcode = 'P0001'; end if;
  loop
    select string_agg(substr(chars, 1 + floor(random() * length(chars))::int, 1), '') into v_pnr
      from generate_series(1, 6);
    exit when not exists (select 1 from public.bookings where pnr = v_pnr);
  end loop;
  begin
    insert into public.bookings (pnr, user_id, flight_uid, seat, passenger_name, price)
    values (v_pnr, v_uid, f.id, p_seat, p_name, coalesce(f.price, 0))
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
     and exists (select 1 from public.flights f where f.id = b.flight_uid and f.status = 'scheduled')
  returning * into v_row;
  if not found then raise exception 'CANNOT_CANCEL' using errcode = 'P0001'; end if;
  return v_row;
end $$;

-- 팔린 좌석 번호만 (다른 승객의 이름·예약번호는 보이지 않음)
create or replace function public.taken_seats(p_flight_uid text)
returns setof text language sql stable security definer set search_path = public as $$
  select seat from public.bookings where flight_uid = p_flight_uid and status = 'confirmed'
$$;

revoke execute on function public.book_ticket(text, text, text) from public, anon;
revoke execute on function public.cancel_ticket(uuid) from public, anon;
grant execute on function public.book_ticket(text, text, text) to authenticated;
grant execute on function public.cancel_ticket(uuid) to authenticated;
grant execute on function public.taken_seats(text) to anon, authenticated;

-- 4) 티켓으로 보낸 요청 ------------------------------------------------------
alter table public.requests add column if not exists booking_id uuid references public.bookings(id) on delete set null;
alter table public.requests add column if not exists passenger_name text;
alter table public.requests drop constraint if exists requests_passenger_name_check;
alter table public.requests add constraint requests_passenger_name_check
  check (passenger_name is null or char_length(passenger_name) <= 40);

create or replace function public.requests_assign_flight()
returns trigger language plpgsql security definer set search_path = public as $$
declare f public.flights; b public.bookings;
begin
  -- 고객 앱(티켓): 내 예약인지 확인하고 운항편·기체·좌석·이름을 예약 값으로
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
    new.passenger_name := b.passenger_name;
    return new;
  end if;
  -- 좌석 QR(웹): 기체 번호로 운항 중인 운항편을 찾음. 이름은 받지 않음
  new.passenger_name := null;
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

-- 5) 비행 시작: 예정·종료된 운항편을 시작하면 시작 시각을 새로 -------------------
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
        started_at = case when flights.status <> 'active' then now() else flights.started_at end
  returning * into v_row;
  return v_row;
end $$;

grant execute on function public.start_flight(text, date, text, boolean) to anon, authenticated;
