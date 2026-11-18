import { createContext, useContext, useEffect, useState, type ReactNode } from 'react';
import type { Session } from '@supabase/supabase-js';
import { supabase } from './supabase';
import type { AdminProfile } from './types';

const DOMAIN = 'ops.cabincare.test'; // tool/create_admin_account.dart 와 같음

interface AuthState {
  ready: boolean;
  session: Session | null;
  profile: AdminProfile | null;
  signIn: (id: string, password: string) => Promise<void>;
  signOut: () => Promise<void>;
}

const Ctx = createContext<AuthState | null>(null);

/** 'admin01' → 'admin01@ops.cabincare.test' (이메일을 넣으면 그대로) */
export const loginEmail = (id: string) => (id.includes('@') ? id.trim() : `${id.trim().toLowerCase()}@${DOMAIN}`);

async function loadProfile(userId: string): Promise<AdminProfile | null> {
  const { data } = await supabase.from('admin_profiles').select('admin_id, display_name').eq('user_id', userId).maybeSingle();
  return data;
}

export function AuthProvider({ children }: { children: ReactNode }) {
  const [ready, setReady] = useState(false);
  const [session, setSession] = useState<Session | null>(null);
  const [profile, setProfile] = useState<AdminProfile | null>(null);

  useEffect(() => {
    let alive = true;
    supabase.auth.getSession().then(async ({ data }) => {
      const s = data.session;
      const p = s ? await loadProfile(s.user.id) : null;
      if (!alive) return;
      if (s && !p) await supabase.auth.signOut(); // 명단에 없는 계정이 남아 있으면 정리
      setSession(p ? s : null);
      setProfile(p);
      setReady(true);
    });
    const { data: sub } = supabase.auth.onAuthStateChange((event) => {
      if (event === 'SIGNED_OUT') {
        setSession(null);
        setProfile(null);
      }
    });
    return () => {
      alive = false;
      sub.subscription.unsubscribe();
    };
  }, []);

  async function signIn(id: string, password: string) {
    const { data, error } = await supabase.auth.signInWithPassword({ email: loginEmail(id), password });
    if (error || !data.session) throw new Error('아이디 또는 비밀번호가 맞지 않습니다.');
    const p = await loadProfile(data.session.user.id);
    if (!p) {
      await supabase.auth.signOut();
      throw new Error('운영 관리자 계정이 아닙니다.');
    }
    setSession(data.session);
    setProfile(p);
  }

  async function signOut() {
    await supabase.auth.signOut();
  }

  return <Ctx.Provider value={{ ready, session, profile, signIn, signOut }}>{children}</Ctx.Provider>;
}

export function useAuth(): AuthState {
  const v = useContext(Ctx);
  if (!v) throw new Error('AuthProvider 밖에서 useAuth');
  return v;
}
