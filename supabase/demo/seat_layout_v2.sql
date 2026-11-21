-- 시연 DB: 실제 B777-300ER 좌석 배치도로 바꾸기 (2026-11-22)
-- Supabase 시연 프로젝트 > SQL Editor 에서 한 번 실행. 여러 번 실행해도 같은 결과.
--   좌석 규칙: 일등석 1–2열 A·D·E·J / 프레스티지 7–15열(13열 없음) A·B·D·E·F·H·J / 일반석 28–53열 A–H·J
--             (41열 가운데 없음, 52·53열 C·G 없음) — 앱 packages/cabin_core/lib/models/cabin_layout.dart 와 같음
--   비즈니스 범위 1–12열 → 1–15열, 담당 구역 숫자·좌석 문자, 시연 QR 좌석 8K → 8J
--   요청 기록·운항 상태·승무원 계정은 그대로

-- 1) 좌석 규칙 · 등급ㅌㅂ
create or replace function public.valid_seat(s text)
returns boolean language sql immutable as $$
  select coalesce(
    s ~ '^[12][ADEJ]$'
    or s ~ '^([789]|1[01245])[ABDEFHJ]$'
    or s ~ '^(2[89]|3[0-9]|40|4[2-9]|5[01])[A-HJ]$'
    or s ~ '^41[ABCGHJ]$'
    or s ~ '^5[23][ABDEFHJ]$', false)
$$;

create or replace function public.seat_cabin(s text)
returns text language sql immutable as $$
  select case when s ~ '^([1-9]|1[0-5])[A-Z]$' then 'business' else 'economy' end
$$;

-- 2) 시연 QR 좌석: 프레스티지에 K석이 없어짐 → 8K 를 8J 로 (탑승객 이름·예약번호는 그대로)
update public.demo_seats set seat = '8J' where seat = '8K' and not exists (select 1 from public.demo_seats where seat = '8J');

-- 3) 담당 구역 (나누는 방식은 그대로: 사무장 일등석, 부사무장 프레스티지, 일반석은 앞·뒤 × 왼쪽·오른쪽)
drop table if exists pg_temp.demo_crew;
create temp table demo_crew (crew_id text, purser boolean, zf int, zt int, duty text, seats text);
insert into demo_crew values
  ('crew01', true,  1,  2,  'PURSER', null),
  ('crew02', false, 7,  15, 'AP',     null),
  ('crew03', false, 28, 40, 'YAL',    'ABCD'),
  ('crew04', false, 28, 40, 'YAR',    'EFGHJ'),
  ('crew05', false, 41, 53, 'YBL',    'ABCD'),
  ('crew06', false, 41, 53, 'YBR',    'EFGHJ');
-- 구역을 먼저 비워서 고치는 도중 겹침 검사에 걸리지 않게
update public.crew_assignments set zone_from = null, zone_to = null, zone_seats = null, is_purser = false
 where flight_uid = 'KE901-20261127';
update public.crew_assignments a
   set is_purser = v.purser, zone_from = v.zf, zone_to = v.zt, duty_code = v.duty, zone_seats = v.seats
  from demo_crew v join public.crew_profiles p on p.crew_id = v.crew_id
 where a.flight_uid = 'KE901-20261127' and a.user_id = p.user_id;

-- 확인: 6줄 + 시연 좌석 6개
select a.duty_code, p.display_name, a.zone_from || '–' || a.zone_to || '열 ' || coalesce(a.zone_seats, '전체') as zone
  from public.crew_assignments a join public.crew_profiles p on p.user_id = a.user_id
 where a.flight_uid = 'KE901-20261127'
 order by a.is_purser desc, a.zone_from, a.zone_seats;
select seat, passenger_name, duty_code, public.valid_seat(seat) as ok from public.demo_seats order by seat;
