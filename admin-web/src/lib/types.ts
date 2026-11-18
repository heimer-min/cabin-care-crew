export type FlightStatus = 'scheduled' | 'active' | 'closed' | 'cancelled';

export interface Flight {
  id: string;
  flight_no: string;
  flight_date: string; // YYYY-MM-DD (출발 공항 현지 날짜)
  tail_no: string;
  status: FlightStatus;
  origin: string | null;
  destination: string | null;
  dep_time: string | null;
  arr_time: string | null;
  sched_dep_time: string | null;
  price: number | null;
  started_at: string | null;
  ended_at: string | null;
  cancelled_at: string | null;
}

export interface Route {
  flight_no: string;
  origin: string;
  destination: string;
  dep_local: string; // 'HH:MM:SS'
  duration_min: number;
  days: number[]; // 1=월 … 7=일
  valid_from: string;
  valid_to: string;
  default_tail: string | null;
  price: number;
  active: boolean;
  updated_at: string;
}

export interface Aircraft {
  tail_no: string;
  model: string | null;
  in_service: boolean;
  created_at: string;
}

export interface Airport {
  code: string;
  tz: string;
}

export interface AuditRow {
  id: number;
  at: string;
  actor_label: string | null;
  action: string;
  target: string | null;
  detail: Record<string, unknown> | null;
}

export interface AdminProfile {
  admin_id: string;
  display_name: string;
}

export type CrewRank = 'purser' | 'crew';
export type CrewStatus = 'active' | 'leave' | 'sick';

export interface CrewProfile {
  user_id: string;
  crew_id: string;
  display_name: string;
  rank: CrewRank;
  status: CrewStatus;
  qualified_models: string[];
}

export interface Assignment {
  id: string;
  flight_uid: string;
  user_id: string;
  is_purser: boolean;
  zone_from: number | null;
  zone_to: number | null;
  flight: Flight;
}

export interface CrewWarning {
  kind: 'connection' | 'daily' | 'monthly' | 'qualification' | 'leave' | 'no_purser';
  crew_id: string | null;
  display_name: string | null;
  flight_uid: string | null;
  detail: string;
}
