// CABIN CARE 데이터 계층
// config.js 에 Supabase 정보가 있으면 서버(실시간)로, 없으면 localStorage(같은 브라우저)로 동작합니다.
(function () {
  const cfg = window.CABIN_CONFIG || {};
  const useServer = !!(cfg.SUPABASE_URL && cfg.SUPABASE_ANON_KEY && window.supabase);
  const TABLE = 'requests';

  const STATUS_LABEL = { pending: '접수됨', in_progress: '준비 중', done: '완료' };

  // ---------- Supabase ----------
  function serverApi() {
    const db = window.supabase.createClient(cfg.SUPABASE_URL, cfg.SUPABASE_ANON_KEY);
    const ok = ({ data, error }) => { if (error) throw error; return data; };
    return {
      mode: 'server',
      async create(r) { return ok(await db.from(TABLE).insert(r).select().single()); },
      async list(flight) {
        return ok(await db.from(TABLE).select('*').eq('flight', flight)
          .order('created_at', { ascending: false }).limit(200));
      },
      async getMany(ids) {
        if (!ids.length) return [];
        return ok(await db.from(TABLE).select('*').in('id', ids).order('created_at', { ascending: false }));
      },
      async setStatus(id, status, handledBy) {
        const patch = { status };
        if (handledBy !== undefined) patch.handled_by = handledBy || null;
        return ok(await db.from(TABLE).update(patch).eq('id', id).select().single());
      },
      async remove(id) { ok(await db.from(TABLE).delete().eq('id', id)); },
      // 승객 취소: 아직 '접수됨'일 때만 지운다. 지웠으면 true, 승무원이 이미 확인했으면 false
      async cancel(id) {
        return ok(await db.from(TABLE).delete().eq('id', id).eq('status', 'pending').select()).length > 0;
      },
      async clearFlight(flight) { ok(await db.from(TABLE).delete().eq('flight', flight)); },
      // onChange(eventType, newRow, oldRow)
      subscribe(flight, onChange) {
        const ch = db.channel('requests-' + flight + '-' + Math.random().toString(36).slice(2))
          .on('postgres_changes',
            { event: '*', schema: 'public', table: TABLE, filter: 'flight=eq.' + flight },
            p => onChange(p.eventType, p.new, p.old))
          .subscribe();
        return () => db.removeChannel(ch);
      },
    };
  }

  // ---------- localStorage (시연/오프라인) ----------
  function localApi() {
    const KEY = 'cabin-care-requests-v2';
    const bc = 'BroadcastChannel' in window ? new BroadcastChannel('cabin-care') : null;
    const load = () => { try { return JSON.parse(localStorage.getItem(KEY) || '[]'); } catch { return []; } };
    const save = v => { try { localStorage.setItem(KEY, JSON.stringify(v.slice(0, 200))); } catch {} };
    const emit = (type, n, o) => bc && bc.postMessage({ type, n, o });
    const listeners = new Set();
    const fire = (type, n, o) => listeners.forEach(f => f(type, n, o));
    if (bc) bc.onmessage = e => fire(e.data.type, e.data.n, e.data.o);
    return {
      mode: 'local',
      async create(r) {
        const now = new Date().toISOString();
        const row = { id: crypto.randomUUID(), created_at: now, updated_at: now, status: 'pending', handled_by: null, ...r };
        const v = load(); v.unshift(row); save(v);
        fire('INSERT', row); emit('INSERT', row);
        return row;
      },
      async list(flight) { return load().filter(r => r.flight === flight); },
      async getMany(ids) { return load().filter(r => ids.includes(r.id)); },
      async setStatus(id, status, handledBy) {
        const v = load(); const r = v.find(x => x.id === id); if (!r) return null;
        r.status = status; r.updated_at = new Date().toISOString();
        if (handledBy !== undefined) r.handled_by = handledBy || null;
        save(v); fire('UPDATE', r); emit('UPDATE', r);
        return r;
      },
      async remove(id) { const o = load().find(x => x.id === id); save(load().filter(x => x.id !== id)); fire('DELETE', null, o); emit('DELETE', null, o); },
      async cancel(id) {
        const o = load().find(x => x.id === id);
        if (!o || o.status !== 'pending') return false;
        await this.remove(id);
        return true;
      },
      async clearFlight(flight) { const all = load(); save(all.filter(x => x.flight !== flight)); all.filter(x => x.flight === flight).forEach(o => { fire('DELETE', null, o); emit('DELETE', null, o); }); },
      subscribe(flight, onChange) {
        const f = (t, n, o) => { const r = n || o; if (r && r.flight === flight) onChange(t, n, o); };
        listeners.add(f);
        return () => listeners.delete(f);
      },
    };
  }

  window.CabinAPI = Object.assign(useServer ? serverApi() : localApi(), {
    STATUS_LABEL,
    defaultFlight: (cfg.DEFAULT_FLIGHT || 'DEMO').toUpperCase(),
    esc: t => String(t ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c])),
    timeText: iso => new Date(iso).toLocaleTimeString('ko-KR', { hour: '2-digit', minute: '2-digit' }),
  });
})();
