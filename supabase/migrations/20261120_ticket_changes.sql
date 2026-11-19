-- v4.7 승객 예약 변경 · 지난 티켓 숨기기 · 직원 잠금 검사 고침 · 지연 원래 시각
-- 20261120_staff.sql 다음에 실행. 여러 번 실행해도 됨.
--
-- 1) 예약 변경(rebook_ticket): 결항편만 → 출발 전 예정 편도 가능 (같은 출발·도착 공항, 편명·날짜·시간은 자유)
--    예약번호·이름·결제 금액은 그대로, 어디서 옮겼는지(rebooked_from)와 이유(rebook_kind)를 남긴다
-- 2) 티켓 숨기기(hide_ticket): 취소·결항·지난 티켓만 승객 목록에서 숨김. 예약 행은 지우지 않음(운영 기록 유지)
-- 3) 직원 잠금: '앞으로 배치된 편' 검사에서 날짜가 지난 예정 편(비행 시작을 안 한 편)은 빼고, 어떤 편인지 알려 줌
-- 4) 운항편 수정: 처음 정한 출발(sched_dep_time)이 비어 있으면 바꾸기 전 출발로 채움(지연이 0분으로 보이던 일)

-- 1) 예약 변경 -----------------------------------------------------------------------------
alter table public.bookings add column if not exists rebook_kind text;
alter table public.bookings drop constraint if exists bookings_rebook_kind_check;
alter table public.bookings add constraint bookings_rebook_kind_check check (rebook_kind in ('cancel', 'change'));
update public.bookings set rebook_kind = 'cancel' where rebooked_from is not null and rebook_kind is null;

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

-- 2) 티켓 숨기기 ---------------------------------------------------------------------------
alter table public.bookings add column if not exists hidden_at timestamptz;

create or replace function public.hide_ticket(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare b public.bookings; f public.flights;
begin
  if auth.uid() is null then raise exception 'LOGIN_REQUIRED' using errcode = 'P0001'; end if;
  select * into b from public.bookings where id = p_id and user_id = auth.uid();
  if not found then raise exception 'CANNOT_HIDE' using errcode = 'P0001'; end if;
  select * into f from public.flights where id = b.flight_uid;
  -- 앞으로 탈 티켓은 실수로 숨기지 않게 막음: 취소 · 결항 · 종료 · 도착 시각(없으면 출발일 다음 날)이 지난 것만
  if not (b.status = 'cancelled' or f.status in ('closed', 'cancelled')
          or coalesce(f.arr_time, (f.flight_date + 1)::timestamp at time zone 'Asia/Seoul') < now()) then
    raise exception 'CANNOT_HIDE' using errcode = 'P0001';
  end if;
  update public.bookings set hidden_at = now() where id = b.id and hidden_at is null;
end $$;
revoke execute on function public.hide_ticket(uuid) from public, anon;
grant execute on function public.hide_ticket(uuid) to authenticated;

-- 3) 직원 잠금 ---------------------------------------------------------------------------
-- 남은 편: 운항 중, 또는 아직 도착 전인 예정 편. 오류에 편 목록을 붙임 → HAS_ASSIGNMENTS:2:KE901 11/21, KE902 11/21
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
revoke all on function public.admin_set_staff_locked(uuid, boolean) from public, anon;
grant execute on function public.admin_set_staff_locked(uuid, boolean) to authenticated;

-- 4) 운항편 수정: 원래 출발 시각 지키기 ------------------------------------------------------
create or replace function public.admin_update_flight(
  p_id text, p_tail text, p_dep_local time, p_dep_day_offset int, p_duration_min int, p_price int)
returns public.flights language plpgsql security definer set search_path = public as $$
declare f public.flights; v_dep timestamptz; v_arr timestamptz; v_row public.flights;
begin
  perform public.ops_require_admin();
  select * into f from public.flights where id = p_id;
  if not found then raise exception 'NO_FLIGHT' using errcode = 'P0001'; end if;
  if f.status <> 'scheduled' then raise exception 'NOT_SCHEDULED' using errcode = 'P0001'; end if;
  if f.origin is null then raise exception 'NO_SCHEDULE' using errcode = 'P0001'; end if;
  if p_duration_min is null or p_duration_min not between 10 and 1200 then raise exception 'BAD_DURATION' using errcode = 'P0001'; end if;
  if p_price is null or p_price < 0 then raise exception 'BAD_PRICE' using errcode = 'P0001'; end if;
  if coalesce(p_dep_day_offset, 0) not between 0 and 1 then raise exception 'BAD_DATE' using errcode = 'P0001'; end if;
  p_tail := upper(coalesce(p_tail, ''));
  v_dep := public.ops_local_time(f.flight_date, p_dep_local, f.origin, coalesce(p_dep_day_offset, 0));
  v_arr := v_dep + make_interval(mins => p_duration_min);
  perform public.ops_check_tail(p_tail, v_dep, v_arr, f.id);
  update public.flights
     set tail_no = p_tail, dep_time = v_dep, arr_time = v_arr, price = p_price,
         sched_dep_time = coalesce(sched_dep_time, f.dep_time, v_dep)
   where id = f.id
  returning * into v_row;
  return v_row;
end $$;
