-- CABIN CARE · (선택) 요청 처리를 승무원 계정만 하도록 조이기
-- ⚠️ 최종 시연 타입이 '승무원 로그인 포함'(C·D)으로 정해졌을 때만 실행하세요.
--    실행하면 로그인이 없는 구성(기본·A·B)의 승무원 앱과 승무원 웹 보드(crew.html)는
--    요청 상태를 바꿀 수 없게 됩니다. 승객 웹(QR)·고객 앱의 요청 보내기는 그대로.
-- 되돌리려면 supabase/schema.sql 의 "demo update"·"demo delete" 정책 부분을 다시 실행.

-- 이 사용자가 승무원 명단에 있는지
create or replace function public.is_crew() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.crew_profiles where user_id = auth.uid())
$$;
grant execute on function public.is_crew() to anon, authenticated;

-- 요청 상태 변경: 승무원만
drop policy if exists "demo update" on public.requests;
drop policy if exists "crew update" on public.requests;
create policy "crew update" on public.requests for update to authenticated using (public.is_crew()) with check (public.is_crew());

-- 요청 삭제: 승무원, 또는 고객 앱 회원이 자기 티켓의 '접수됨' 요청을 취소할 때. QR 승객 취소는 status = pending 조건으로 허용
drop policy if exists "demo delete" on public.requests;
drop policy if exists "crew or pending delete" on public.requests;
create policy "crew or pending delete" on public.requests for delete to anon, authenticated
  using (public.is_crew() or status = 'pending');

-- 비행 시작·종료는 여기서 조이지 않는다: 권한만 빼면 고객 앱 회원(authenticated)이 여전히 부를 수 있어서,
-- 제대로 막으려면 start_flight·end_flight 함수 안에 `if not public.is_crew() then raise ...`를 넣어야 한다.
-- 최종 시연 타입이 정해지면 그때 함수와 함께 추가할 것.
