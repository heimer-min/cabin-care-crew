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
  price: number | null; // 일반석
  business_price?: number | null; // 비즈니스석 (v4.9)
  started_at: string | null;
  ended_at: string | null;
  cancelled_at: string | null;
}

export interface Route {
  id: string; // v4.5: 같은 편명이 기간(시즌)별로 여러 줄
  flight_no: string;
  origin: string;
  destination: string;
  dep_local: string; // 'HH:MM:SS'
  duration_min: number;
  days: number[]; // 1=월 … 7=일
  valid_from: string;
  valid_to: string;
  default_tail: string | null;
  price: number; // 일반석
  business_price: number | null; // 비즈니스석 (v4.9)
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

export interface BookingSummary {
  confirmed: number;
  cancelled: number;
  revenue: number;
  pending: number;
  rebooked_in: number;
}

export interface PassengerRow {
  seat: string;
  passenger_name: string;
  pnr: string;
  status: 'confirmed' | 'cancelled' | 'rebooked';
  created_at: string;
  cancelled_at: string | null;
  rebooked_from: string | null;
  rebooked_to: string | null;
  price: number;
}

export interface PendingFlight {
  flight_uid: string;
  flight_no: string;
  flight_date: string;
  pending: number;
}

export interface CatalogStatus {
  kind: 'item' | 'meal';
  category: '' | 'drink' | 'comfort';
  name: string;
  note: string | null;
  updated_at: string;
  updated_by: string | null;
}
