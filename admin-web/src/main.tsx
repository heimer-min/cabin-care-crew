import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { BrowserRouter, Navigate, Route, Routes, useSearchParams } from 'react-router';
import './index.css';
import { AuthProvider, useAuth } from './lib/auth';
import { ToastProvider } from './components/ui';
import { Layout } from './components/Layout';
import { Login } from './pages/Login';
import { FlightsPage } from './pages/Flights';
import { SchedulesPage } from './pages/Schedules';
import { AircraftPage } from './pages/Aircraft';
import { AuditPage } from './pages/Audit';
import { FlightDetailPage } from './pages/FlightDetail';
import { DashboardPage } from './pages/Dashboard';
import { ServiceItemsPage } from './pages/ServiceItems';
import { CrewRosterPage } from './pages/CrewRoster';
import { StaffPage } from './pages/Staff';
import { MemberDetailPage, MembersPage } from './pages/Members';
import { StaffDetailPage } from './pages/StaffDetail';
import { AiUsagePage } from './pages/AiUsage';

const queryClient = new QueryClient({ defaultOptions: { queries: { staleTime: 15_000, refetchOnWindowFocus: true, retry: 1 } } });

function Protected() {
  const { ready, session } = useAuth();
  if (!ready) return <div className="p-10 text-center text-sm text-muted">불러오는 중…</div>;
  return session ? <Layout /> : <Navigate to="/login" replace />;
}

// 예전 주소 '/bookings?flight=…' → 운항편 상세 (v4.5)
function OldBookings() {
  const [p] = useSearchParams();
  const id = p.get('flight');
  return <Navigate to={id ? `/flights/${id}` : '/flights'} replace />;
}

// 개발 중 공통 파일을 고치면 이 파일이 다시 실행된다 → 화면 뿌리(root)는 한 번만 만들고 다시 그리기만
const container = document.getElementById('root')! as HTMLElement & { _root?: ReturnType<typeof createRoot> };
container._root ??= createRoot(container);
container._root.render(
  <StrictMode>
    <QueryClientProvider client={queryClient}>
      <AuthProvider>
        <ToastProvider>
          <BrowserRouter>
            <Routes>
              <Route path="/login" element={<Login />} />
              <Route element={<Protected />}>
                <Route path="/dashboard" element={<DashboardPage />} />
                <Route path="/flights" element={<FlightsPage />} />
                <Route path="/flights/:id" element={<FlightDetailPage />} />
                <Route path="/crew" element={<CrewRosterPage />} />
                <Route path="/service-items" element={<ServiceItemsPage />} />
                <Route path="/staff" element={<StaffPage />} />
                <Route path="/staff/:id" element={<StaffDetailPage />} />
                <Route path="/members" element={<MembersPage />} />
                <Route path="/members/:id" element={<MemberDetailPage />} />
                <Route path="/schedules" element={<SchedulesPage />} />
                {/* 예전 주소 (v4.5) */}
                <Route path="/bookings" element={<OldBookings />} />
                <Route path="/crew/schedule" element={<Navigate to="/crew" replace />} />
                <Route path="/menu" element={<Navigate to="/service-items" replace />} />
                <Route path="/routes" element={<Navigate to="/schedules" replace />} />
                <Route path="/aircraft" element={<AircraftPage />} />
                <Route path="/audit" element={<AuditPage />} />
                <Route path="/ai-usage" element={<AiUsagePage />} />
              </Route>
              <Route path="*" element={<Navigate to="/dashboard" replace />} />
            </Routes>
          </BrowserRouter>
        </ToastProvider>
      </AuthProvider>
    </QueryClientProvider>
  </StrictMode>,
);
