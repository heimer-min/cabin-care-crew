-- ② 실제 편명·노선·기종으로 수정 (한 번에 모두 되거나, 문제가 있으면 하나도 바뀌지 않습니다)
-- ⚠️ 관리자 페이지(포트폴리오) 프로젝트 aeivpynpmwbkmbmoxose 에서만 실행. 시연 프로젝트에서는 실행하지 않습니다.
-- 내일(한국 날짜)부터의 '예정' 편만 바꿉니다. 지난 편·운항 중인 편·결항 편은 그대로입니다.
-- 여러 번 실행해도 같은 결과입니다. 바꾸기 전 값은 backup_20261124 에 남습니다(앱·웹에서는 안 보임).
-- 근거: flightmapper.net 2026 동계 시간표, 대한항공 공식 항공기 목록 (2026-11-24 확인)
-- 가격은 실제 운임이 아니라 시연용입니다.
begin;

-- 0) 다른 프로젝트에서 잘못 실행하는 것 막기
do $$ begin
  if to_regclass('public.routes') is null or not exists (select 1 from public.aircraft where tail_no = 'HLTEST')
     or to_regclass('public.demo_seats') is not null then
    raise exception '관리자(포트폴리오) 프로젝트가 아닙니다. 아무것도 바꾸지 않았습니다.';
  end if;
end $$;

-- 1) 바꾸기 전 값 남기기 (처음 실행할 때만)
create schema if not exists backup_20261124;
revoke all on schema backup_20261124 from public;
create table if not exists backup_20261124.airports         as select * from public.airports;
create table if not exists backup_20261124.aircraft         as select * from public.aircraft;
create table if not exists backup_20261124.routes           as select * from public.routes;
create table if not exists backup_20261124.flights          as select * from public.flights;
create table if not exists backup_20261124.crew_assignments as select * from public.crew_assignments;
create table if not exists backup_20261124.bookings         as select * from public.bookings;
create table if not exists backup_20261124.crew_models      as select user_id, qualified_models from public.crew_profiles;

-- 2) 공항·기체
insert into public.airports (code, tz) values ('CDG', 'Europe/Paris') on conflict (code) do nothing;
insert into public.aircraft (tail_no, model) values
  ('HL8250', 'B777-300ER'), ('HL8274', 'B777-300ER'), ('HL8001', 'A330-300'), ('HL8505', 'A321neo')
on conflict (tail_no) do update set model = excluded.model;

-- 3) 정기 스케줄
update public.routes set origin = 'ICN', destination = 'CDG', dep_local = '12:05', duration_min = 870,   -- 18:35 도착 (시연 DB와 같음)
       days = '{1,2,3,4,5,6}', default_tail = 'HL8250', price = 1500000, business_price = 4500000 where flight_no = 'KE901';
update public.routes set origin = 'CDG', destination = 'ICN', dep_local = '21:00', duration_min = 740,   -- 다음 날 17:20 도착
       days = '{1,2,3,4,5,6}', default_tail = 'HL8250', price = 1500000, business_price = 4500000 where flight_no = 'KE902';
update public.routes set dep_local = '08:50', duration_min = 115, default_tail = 'HL8001' where flight_no = 'KE723';
update public.routes set dep_local = '11:55', duration_min = 130, default_tail = 'HL8001' where flight_no = 'KE724';
update public.routes set flight_no = 'KE1065', dep_local = '10:05', duration_min = 75, default_tail = 'HL8505' where flight_no = 'KE1201';
update public.routes set flight_no = 'KE1198', dep_local = '12:00', duration_min = 75, default_tail = 'HL8505' where flight_no = 'KE1206';
update public.routes set active = false where flight_no = 'KE1231';   -- 시험용 (지우지 않고 사용 끔)

-- 4) 운항편
do $$
declare
  v_from date := (now() at time zone 'Asia/Seoul')::date + 1;
  f record; r public.routes; v_no text; v_id text; v_dep timestamptz; v_tail text; v_used boolean;
  n_upd int := 0; n_del int := 0; n_new int := 0; v_kept text[] := '{}';
begin
  -- 4-1) 시험용 편: 예약·요청이 없을 때만 지움
  for f in select * from public.flights where flight_no in ('KE0000','KE1111','KE1234','KE7777') and status <> 'active' loop
    if exists (select 1 from public.bookings where flight_uid = f.id) or exists (select 1 from public.requests where flight_uid = f.id) then
      v_kept := v_kept || f.id;
    else
      delete from public.flights where id = f.id; n_del := n_del + 1;
    end if;
  end loop;

  -- 4-2) KE901·902·723·724
  for f in select * from public.flights where flight_no in ('KE901','KE902','KE723','KE724')
            and status = 'scheduled' and flight_date >= v_from order by flight_date, flight_no loop
    if f.flight_no in ('KE901','KE902') and extract(isodow from f.flight_date) = 7 then
      v_used := exists (select 1 from public.bookings where flight_uid = f.id and status = 'confirmed')
             or exists (select 1 from public.requests where flight_uid = f.id);
      if v_used then v_kept := v_kept || f.id;
      else
        delete from public.bookings where flight_uid = f.id;   -- 취소된 예약만 남아 있음 (backup에 있음)
        delete from public.flights where id = f.id; n_del := n_del + 1;
      end if;
      continue;
    end if;
    select * into strict r from public.routes where flight_no = f.flight_no and f.flight_date between valid_from and valid_to;
    v_dep  := (f.flight_date + r.dep_local) at time zone (select tz from public.airports where code = r.origin);
    -- 파리 편은 다음 날 저녁에 돌아오므로 두 대를 번갈아 (월·수·금 HL8250 / 화·목·토 HL8274)
    v_tail := case when f.flight_no in ('KE901','KE902') and extract(isodow from f.flight_date)::int % 2 = 0 then 'HL8274' else r.default_tail end;
    if f.flight_no in ('KE901','KE902') and f.destination is distinct from r.destination then
      delete from public.crew_assignments where flight_uid = f.id;   -- 비행 시간이 크게 바뀌어 다시 배치해야 함
    end if;
    update public.flights set origin = r.origin, destination = r.destination, tail_no = v_tail, dep_time = v_dep,
           arr_time = v_dep + make_interval(mins => r.duration_min), sched_dep_time = v_dep,
           price = r.price, business_price = coalesce(r.business_price, r.price * 3)
     where id = f.id;
    n_upd := n_upd + 1;
  end loop;

  -- 4-3) 제주 편: 새 편명으로 만들고, 예약·요청이 없는 옛 편은 지움
  for f in select * from public.flights where flight_no in ('KE1201','KE1206')
            and status = 'scheduled' and flight_date >= v_from order by flight_date, flight_no loop
    v_no := case f.flight_no when 'KE1201' then 'KE1065' else 'KE1198' end;
    select * into strict r from public.routes where flight_no = v_no and f.flight_date between valid_from and valid_to;
    v_id  := v_no || '-' || to_char(f.flight_date, 'YYYYMMDD');
    v_dep := (f.flight_date + r.dep_local) at time zone (select tz from public.airports where code = r.origin);
    if not exists (select 1 from public.flights where id = v_id) then
      insert into public.flights (id, flight_no, flight_date, tail_no, status, origin, destination, dep_time, arr_time, sched_dep_time, price, business_price)
      values (v_id, v_no, f.flight_date, r.default_tail, 'scheduled', r.origin, r.destination, v_dep,
              v_dep + make_interval(mins => r.duration_min), v_dep, r.price, coalesce(r.business_price, r.price * 3));
      n_new := n_new + 1;
    end if;
    if exists (select 1 from public.bookings where flight_uid = f.id and status = 'confirmed')
       or exists (select 1 from public.requests where flight_uid = f.id) then
      v_kept := v_kept || f.id;
    else
      delete from public.bookings where flight_uid = f.id;
      delete from public.flights where id = f.id; n_del := n_del + 1;
    end if;
  end loop;

  -- 4-4) 같은 기체가 겹치는 시간에 두 편이면 모두 되돌림
  select a.id as a, b.id as b into f from public.flights a join public.flights b
      on a.tail_no = b.tail_no and a.id < b.id and a.dep_time < b.arr_time and b.dep_time < a.arr_time
   where a.status in ('scheduled','active') and b.status in ('scheduled','active')
     and greatest(a.flight_date, b.flight_date) >= v_from and a.tail_no in ('HL8250','HL8274','HL8001','HL8505') limit 1;
  if found then raise exception '기체 시간이 겹칩니다: % / % — 아무것도 바꾸지 않았습니다.', f.a, f.b; end if;

  raise notice '바꾼 편 %, 지운 편 %, 새로 만든 편 %, 예약·요청이 있어 남긴 편 %', n_upd, n_del, n_new, v_kept;
end $$;

-- 5) 승무원 자격 기종: 바뀐 기종으로 (중복 없이)
update public.crew_profiles p set qualified_models =
  (select array_agg(distinct m order by m) from unnest(array_replace(array_replace(p.qualified_models, 'A380', 'B777-300ER'), 'B737-8', 'A330-300')) m)
 where p.qualified_models && array['A380','B737-8'];

-- 6) 더 쓰지 않는 기체는 '사용 안 함' (앞으로의 편이 없을 때만)
update public.aircraft a set in_service = false
 where a.tail_no in ('HL7777','HL7788') and a.in_service
   and not exists (select 1 from public.flights f where f.tail_no = a.tail_no and f.status in ('scheduled','active')
                     and f.flight_date > (now() at time zone 'Asia/Seoul')::date);
commit;

-- 결과 확인
select flight_no as "편명", origin as "출발", destination as "도착", dep_local as "출발(현지)", duration_min as "소요(분)",
       days as "요일", default_tail as "기체", a.model as "기종", r.active as "사용"
from public.routes r left join public.aircraft a on a.tail_no = r.default_tail order by 1;
