import { createClient } from '@supabase/supabase-js';
import config from '../shared/supabase.json';

/** 공개 키만 쓴다. 지킬 것은 전부 DB 규칙(RLS·함수)이 지킨다 (DESIGN_V4 7장) */
export const supabase = createClient(config.url, config.key, {
  auth: { persistSession: true, storageKey: 'cabin-care-admin' },
});
