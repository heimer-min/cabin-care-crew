-- ① 미리보기 (읽기만 합니다. 아무것도 바꾸지 않습니다)
-- ⚠️ 관리자 페이지(포트폴리오) 프로젝트 aeivpynpmwbkmbmoxose 에서 실행. 시연 프로젝트에서는 실행하지 않습니다.
-- 2번 파일을 실행하면 바뀔 편과, 예약·요청·승무원 배치 수를 보여 줍니다.
with t as (select (now() at time zone 'Asia/Seoul')::date + 1 as d),
f as (
  select f.*,
    (select count(*) from public.bookings b where b.flight_uid = f.id and b.status = 'confirmed') as booked,
    (select count(*) from public.requests r where r.flight_uid = f.id) as reqs,
    (select count(*) from public.crew_assignments c where c.flight_uid = f.id) as crew
  from public.flights f)
select
  case
    when flight_no in ('KE0000','KE1111','KE1234','KE7777') then
      case when booked + reqs > 0 then '시험용 · 예약이나 요청이 있어 남김' else '시험용 · 지움' end
    when flight_no in ('KE901','KE902') and extract(isodow from flight_date) = 7 then
      case when booked + reqs > 0 then '일요일 · 예약이나 요청이 있어 예전 값 그대로 남김' else '일요일(실제 운휴) · 지움' end
    when flight_no in ('KE901','KE902') then '파리 노선으로 변경 (승무원 배치 비움)'
    when flight_no in ('KE723','KE724') then '시각·기체 변경'
    else case when booked + reqs > 0 then '예약이나 요청이 있어 남김 (새 편은 따로 만듦)' else '지우고 새 편명으로 만듦' end
  end as "할 일",
  flight_no as "편명", count(*) as "편 수", sum(booked) as "확정 예약", sum(reqs) as "요청", sum(crew) as "승무원 배치",
  min(flight_date) as "첫 날", max(flight_date) as "끝 날"
from f, t
where (flight_no in ('KE901','KE902','KE723','KE724','KE1201','KE1206') and status = 'scheduled' and flight_date >= t.d)
   or (flight_no in ('KE0000','KE1111','KE1234','KE7777') and status <> 'active')
group by 1, 2 order by 2, 1;
