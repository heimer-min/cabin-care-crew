-- ③ 되돌리기 (2번을 실행한 뒤 예전으로 돌아가고 싶을 때만)
-- 주의: 2번 실행 뒤 새 편(KE1065·KE1198)에 예약이나 요청이 생겼으면 그 편은 남깁니다.
begin;
do $$ begin if to_regclass('backup_20261124.flights') is null then raise exception '백업이 없습니다.'; end if; end $$;
delete from public.flights f where f.flight_no in ('KE1065','KE1198') and f.status = 'scheduled'
   and not exists (select 1 from backup_20261124.flights b where b.id = f.id)
   and not exists (select 1 from public.bookings k where k.flight_uid = f.id) and not exists (select 1 from public.requests q where q.flight_uid = f.id);
update public.aircraft a set model = b.model, in_service = b.in_service from backup_20261124.aircraft b where b.tail_no = a.tail_no;
insert into public.flights select b.* from backup_20261124.flights b on conflict (id) do nothing;
update public.flights f set origin = b.origin, destination = b.destination, tail_no = b.tail_no, dep_time = b.dep_time, arr_time = b.arr_time,
       sched_dep_time = b.sched_dep_time, price = b.price, business_price = b.business_price
  from backup_20261124.flights b where b.id = f.id and f.status = 'scheduled' and f.flight_no in ('KE901','KE902','KE723','KE724');
insert into public.bookings select b.* from backup_20261124.bookings b on conflict do nothing;
update public.routes r set flight_no = b.flight_no, origin = b.origin, destination = b.destination, dep_local = b.dep_local, duration_min = b.duration_min,
       days = b.days, default_tail = b.default_tail, price = b.price, business_price = b.business_price, active = b.active
  from backup_20261124.routes b where b.id = r.id;
alter table public.crew_assignments disable trigger crew_assignments_check;
insert into public.crew_assignments select b.* from backup_20261124.crew_assignments b
 where exists (select 1 from public.flights f where f.id = b.flight_uid) on conflict do nothing;
alter table public.crew_assignments enable trigger crew_assignments_check;
update public.crew_profiles p set qualified_models = b.qualified_models from backup_20261124.crew_models b where b.user_id = p.user_id;
commit;
