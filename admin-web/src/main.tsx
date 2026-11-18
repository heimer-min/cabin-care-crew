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
import { CrewPage } from './pages/Crew';
import { CrewSchedulePage } from './pages/CrewSchedule';

const queryClient = new QueryClient({ defaultOptions: { queries: { staleTime: 15_000, refetchOnWindowFocus: true, retry: 1 } } });

function Protected() {
  const { ready, session } = useAuth();
  if (!ready) return <div className="p-10 text-center text-sm text-muted">불러오는 중…</div>;
  return session ? <Layout /> : <Navigate to="/login" replace />;
}

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <QueryClientProvider client={queryClient}>
      <AuthProvider>
        <ToastProvider>
          <BrowserRouter>
            <Routes>
              <Route path="/login" element={<Login />} />
              <Route element={<Protected />}>
                <Route path="/flights" element={<FlightsPage />} />
                <Route path="/crew" element={<CrewPage />} />
                <Route path="/crew/schedule" element={<CrewSchedulePage />} />
                <Route path="/routes" element={<RoutesPage />} />
                <Route path="/aircraft" element={<AircraftPage />} />
                <Route path="/audit" element={<AuditPage />} />
              </Route>
              <Route path="*" element={<Navigate to="/flights" replace />} />
            </Routes>
          </BrowserRouter>
        </ToastProvider>
      </AuthProvider>
    </QueryClientProvider>
  </StrictMode>,
);
