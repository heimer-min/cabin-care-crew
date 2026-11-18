import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { supabase } from './supabase';
import type { Aircraft, Airport, AuditRow, Flight, Route } from './types';

// 서버 읽기·쓰기. 쓰기는 운영 함수(admin_*) 또는 RLS가 운영 관리자만 허용하는 표 (supabase/migrations/20261119_ops_flights.sql)

async function must<T>(p: PromiseLike<{ data: T | null; error: unknown }>): Promise<T> {
  const { data, error } = await p;
  if (error) throw error;
  return data as T;
}

export const useAirports = () =>
  useQuery({
    queryKey: ['airports'],
    queryFn: async () => {
      const rows = await must<Airport[]>(supabase.from('airports').select('code, tz'));
      return Object.fromEntries(rows.map((a) => [a.code, a.tz])) as Record<string, string>;
    },
    staleTime: Infinity,
  });

export const useAircraft = () =>
  useQuery({
    queryKey: ['aircraft'],
    queryFn: () => must<Aircraft[]>(supabase.from('aircraft').select('tail_no, model, in_service, created_at').order('tail_no', { ascending: true })),
  });

export const useRoutes = () =>
  useQuery({
    queryKey: ['routes'],
    queryFn: () => must<Route[]>(supabase.from('routes').select('*').order('flight_no', { ascending: true })),
  });

export const useFlights = (from: string, to: string) =>
  useQuery({
    queryKey: ['flights', from, to],
    queryFn: () =>
      must<Flight[]>(
        supabase.from('flights').select('*').gte('flight_date', from).lte('flight_date', to)
          .order('flight_date', { ascending: true }).order('dep_time', { ascending: true, nullsFirst: false }).limit(1000),
      ),
  });

export const useFlightStats = (from: string, to: string) =>
  useQuery({
    queryKey: ['flight-stats', from, to],
    queryFn: async () => {
      const rows = await must<{ flight_uid: string; booked: number }[]>(supabase.rpc('admin_flight_stats', { p_from: from, p_to: to }));
      return Object.fromEntries(rows.map((r) => [r.flight_uid, r.booked])) as Record<string, number>;
    },
  });

export const useAudit = () =>
  useQuery({
    queryKey: ['audit'],
    queryFn: () => must<AuditRow[]>(supabase.from('audit_log').select('id, at, actor_label, action, target, detail').order('at', { ascending: false }).limit(200)),
  });

/** 운영 함수 호출 + 관련 목록 새로고침 */
export function useOps() {
  const qc = useQueryClient();
  const refresh = () => Promise.all(['flights', 'flight-stats', 'audit', 'routes', 'aircraft'].map((k) => qc.invalidateQueries({ queryKey: [k] })));
  const rpc = <T,>(fn: string, args: Record<string, unknown>) => must<T>(supabase.rpc(fn, args));
  const m = <A, R>(f: (a: A) => Promise<R>) => useMutation<R, Error, A>({ mutationFn: f, onSuccess: refresh });
  return {
    generate: m((a: { from: string; to: string; flightNos: string[] | null }) =>
      rpc<number>('admin_generate_flights', { p_from: a.from, p_to: a.to, p_flight_nos: a.flightNos })),
    createFlight: m((a: { flightNo: string; date: string; origin: string; destination: string; depLocal: string; durationMin: number; tail: string; price: number }) =>
      rpc('admin_create_flight', {
        p_flight_no: a.flightNo, p_date: a.date, p_origin: a.origin, p_destination: a.destination,
        p_dep_local: a.depLocal, p_duration_min: a.durationMin, p_tail: a.tail, p_price: a.price,
      })),
    updateFlight: m((a: { id: string; tail: string; depLocal: string; dayOffset: number; durationMin: number; price: number }) =>
      rpc('admin_update_flight', {
        p_id: a.id, p_tail: a.tail, p_dep_local: a.depLocal, p_dep_day_offset: a.dayOffset, p_duration_min: a.durationMin, p_price: a.price,
      })),
    cancelFlight: m((id: string) => rpc('admin_cancel_flight', { p_id: id })),
    restoreFlight: m((id: string) => rpc('admin_restore_flight', { p_id: id })),
    deleteFlight: m((id: string) => rpc('admin_delete_flight', { p_id: id })),
    saveRoute: m(async (a: { route: Omit<Route, 'updated_at'>; isNew: boolean }) => {
      const q = a.isNew
        ? supabase.from('routes').insert(a.route).select()
        : supabase.from('routes').update(a.route).eq('flight_no', a.route.flight_no).select();
      const rows = await must<Route[]>(q);
      if (rows.length === 0) throw new Error('ADMIN_ONLY'); // RLS가 막으면 0행
    }),
    deleteRoute: m(async (flightNo: string) => {
      const rows = await must<Route[]>(supabase.from('routes').delete().eq('flight_no', flightNo).select());
      if (rows.length === 0) throw new Error('ADMIN_ONLY');
    }),
    saveAircraft: m(async (a: { tail_no: string; model: string | null; in_service: boolean; isNew: boolean }) => {
      const q = a.isNew
        ? supabase.from('aircraft').insert({ tail_no: a.tail_no, model: a.model, in_service: a.in_service }).select()
        : supabase.from('aircraft').update({ model: a.model, in_service: a.in_service }).eq('tail_no', a.tail_no).select();
      const rows = await must<Aircraft[]>(q);
      if (rows.length === 0) throw new Error('ADMIN_ONLY');
    }),
  };
}
