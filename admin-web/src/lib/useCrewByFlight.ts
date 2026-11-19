import { useMemo } from 'react';
import { useAssignments, useCrew } from './api';

/** 기간 안 운항편별 편성 요약: id → { count, purser(이름) } (UI_SPEC 6.3 승무원 칸, 6.11) */
export function useCrewByFlight(from: string, to: string) {
  const assignments = useAssignments(from, to);
  const crew = useCrew();
  return useMemo(() => {
    const m: Record<string, { count: number; purser: string | null }> = {};
    for (const a of assignments.data ?? []) {
      const s = (m[a.flight_uid] ??= { count: 0, purser: null });
      s.count++;
      if (a.is_purser) s.purser = crew.data?.find((c) => c.user_id === a.user_id)?.display_name ?? '?';
    }
    return m;
  }, [assignments.data, crew.data]);
}
