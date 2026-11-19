-- v4.7 운항편 삭제: 확정 예약이 없으면 지울 수 있게 (예전엔 취소된 예약 기록만 있어도 HAS_BOOKINGS)
-- 20261120_ticket_changes.sql 다음에 실행. 여러 번 실행해도 됨.
-- 취소된 예약 행은 운항편과 함께 지운다(예약 표가 운항편을 가리키므로 남길 수 없음). 몇 건 지웠는지는 변경 기록에.
-- 확정 예약(탈 사람)이 있으면 그대로 거절 → 결항 처리를 쓴다. 기내 요청 기록이 있는 편(비행한 편)도 거절.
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
revoke execute on function public.admin_delete_flight(text) from public, anon;
grant execute on function public.admin_delete_flight(text) to authenticated;
