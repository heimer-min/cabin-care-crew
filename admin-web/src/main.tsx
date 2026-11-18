import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { BrowserRouter, Navigate, Route, Routes } from 'react-router';
import './index.css';
import { AuthProvider, useAuth } from './lib/auth';
import { ToastProvider } from './components/ui';
import { Layout } from './components/Layout';
import { Login } from './pages/Login';
import { FlightsPage } from './pages/Flights';
import { RoutesPage } from './pages/RoutesPage';
import { AircraftPage } from './pages/Aircraft';
import { AuditPage } from './pages/Audit';
import { BookingsPage } from './pages/Bookings';
import { DashboardPage } from './pages/Dashboard';
import { MenuPage } from './pages/Menu';
import { CrewPage } from './pages/Crew';
import { CrewSchedulePage } from './pages/CrewSchedule';

const queryClient = new QueryClient({ defaultOptions: { queries: { staleTime: 15_000, refetchOnWindowFocus: true, retry: 1 } } });

function Protected() {
  const { ready, session } = useAuth();
  if (!ready) return <div className="p-10 text-center text-sm text-muted">불러오는 중…</div>;
  return session ? <Layout /> : <Navigate to="/login" replace />;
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
                <Route path="/bookings" element={<BookingsPage />} />
                <Route path="/crew" element={<CrewPage />} />
                <Route path="/crew/schedule" element={<CrewSchedulePage />} />
                <Route path="/menu" element={<MenuPage />} />
                <Route path="/routes" element={<RoutesPage />} />
                <Route path="/aircraft" element={<AircraftPage />} />
                <Route path="/audit" element={<AuditPage />} />
              </Route>
              <Route path="*" element={<Navigate to="/dashboard" replace />} />
            </Routes>
          </BrowserRouter>
        </ToastProvider>
      </AuthProvider>
    </QueryClientProvider>
  </StrictMode>,
);
