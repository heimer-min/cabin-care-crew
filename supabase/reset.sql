-- CABIN CARE · DB 초기화 (테이블·함수를 모두 지운다)
-- ⚠️ 모든 요청·운항편 데이터가 지워지고 되돌릴 수 없다.
-- 이 파일 바로 뒤에 schema.sql 을 실행하면 최신 구조로 새로 만들어진다.
-- 구조가 크게 바뀌었는데 기존 데이터가 필요 없을 때(시연 준비 등) 사용.

drop table if exists public.requests cascade;
drop table if exists public.bookings cascade;
drop table if exists public.crew_profiles cascade;
drop table if exists public.app_config cascade;
drop table if exists public.flights  cascade;
drop table if exists public.aircraft cascade;

drop function if exists public.start_flight(text, date, text, boolean);
drop function if exists public.end_flight(text);
drop function if exists public.requests_assign_flight();
drop function if exists public.touch_updated_at();
drop function if exists public.requests_fill_summary();
drop function if exists public.valid_request_items(jsonb);
drop function if exists public.book_ticket(text, text, text);
drop function if exists public.cancel_ticket(uuid);
drop function if exists public.taken_seats(text);
drop function if exists public.valid_seat(text);
drop function if exists public.is_crew();
drop function if exists public.set_app_config(text, text);
