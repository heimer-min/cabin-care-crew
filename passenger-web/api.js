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
      // 요청 등록: tail_no 만 보내면 서버가 그 기체의 운항 중인 운항편(flight_uid·flight)을 붙인다
      async create(r) { return ok(await db.from(TABLE).insert(r).select().single()); },
      // 품절·제공 중단 (운영 페이지, v4 5단계): { items: Set('drink|커피'), meals: Set('첫 번째 식사 · 비빔밥') }
      async unavailable() {
        const rows = ok(await db.from('catalog_status').select('kind, category, name'));
        return { items: new Set(rows.filter(r => r.kind === 'item').map(r => r.category + '|' + r.name)), meals: new Set(rows.filter(r => r.kind === 'meal').map(r => r.name)) };
      },
      // 기체 번호로 지금 운항 중인 운항편 (없으면 null)
      async activeFlight(tail) {
        const rows = ok(await db.from('flights').select('*').eq('tail_no', tail).eq('status', 'active').limit(1));
        return rows[0] || null;
      },
      // (시연 브랜치) 탑승권: 그 기체의 운항 중 또는 예정 운항편 (운항 중 먼저, 없으면 null)
      async boardingFlight(tail) {
        const rows = ok(await db.from('flights').select('*').eq('tail_no', tail).in('status', ['active', 'scheduled'])
          .order('dep_time', { ascending: true }).limit(20));
        return rows.find(r => r.status === 'active') || rows[0] || null;
      },
      // (시연 브랜치) 시연 좌석의 탑승객 이름·예약번호 (demo_seats, 없으면 null)
      async demoSeat(seat) {
        try { return ok(await db.from('demo_seats').select('seat, passenger_name, pnr').eq('seat', seat).limit(1))[0] || null; }
        catch (e) { console.warn(e); return null; }
      },
      // 공항 시간대 {ICN: 'Asia/Seoul', CDG: 'Europe/Paris'}
      async airportTz(codes) {
        const rows = ok(await db.from('airports').select('code, tz').in('code', codes));
        return Object.fromEntries(rows.map(r => [r.code, r.tz]));
      },
      // 그 기체의 비행 시작·종료를 실시간으로 알림.
      // (재)연결될 때마다도 한 번 알린다 — 휴대폰 화면이 꺼져 연결이 끊긴 동안 놓친 변경을 보충하기 위해
      watchFlight(tail, onChange) {
        const ch = db.channel('flights-' + tail + '-' + Math.random().toString(36).slice(2))
          .on('postgres_changes', { event: '*', schema: 'public', table: 'flights', filter: 'tail_no=eq.' + tail }, () => onChange())
          .subscribe(status => { if (status === 'SUBSCRIBED') onChange(); });
        return () => db.removeChannel(ch);
      },
      // 운항편(flight_uid)의 요청 목록
      async list(flightUid) {
        return ok(await db.from(TABLE).select('*').eq('flight_uid', flightUid)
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
      async clearFlight(flightUid) { ok(await db.from(TABLE).delete().eq('flight_uid', flightUid)); },
      // 운항편 요청의 변경을 실시간으로. onChange(eventType, newRow, oldRow), onReady: (재)연결될 때마다
      subscribe(flightUid, onChange, onReady) {
        const ch = db.channel('requests-' + flightUid + '-' + Math.random().toString(36).slice(2))
          .on('postgres_changes',
            { event: '*', schema: 'public', table: TABLE, filter: 'flight_uid=eq.' + flightUid },
            p => onChange(p.eventType, p.new, p.old))
          .subscribe(status => { if (status === 'SUBSCRIBED' && onReady) onReady(); });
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
      async unavailable() { return { items: new Set(), meals: new Set() }; },
      async boardingFlight(tail) { return this.activeFlight(tail); },
      async demoSeat() { return null; },
      async airportTz() { return {}; },
      async create(r) {
        const now = new Date().toISOString();
        const f = await this.activeFlight(r.tail_no);
        const row = { id: crypto.randomUUID(), created_at: now, updated_at: now, status: 'pending', handled_by: null, ...r, flight: f.flight_no, flight_uid: f.id };
        const v = load(); v.unshift(row); save(v);
        fire('INSERT', row); emit('INSERT', row);
        return row;
      },
      // 로컬 시연 모드에는 운항편이 없으므로 기체마다 'DEMO' 운항편이 항상 운항 중인 것으로 본다
      async activeFlight(tail) {
        const d = new Date(), ymd = d.getFullYear() + String(d.getMonth() + 1).padStart(2, '0') + String(d.getDate()).padStart(2, '0');
        return { id: 'DEMO-' + ymd, flight_no: 'DEMO', flight_date: ymd.slice(0, 4) + '-' + ymd.slice(4, 6) + '-' + ymd.slice(6), tail_no: tail, status: 'active' };  // 휴대폰 시간대 기준 날짜
      },
      watchFlight() { return () => {}; },
      async list(uid) { return load().filter(r => r.flight_uid === uid); },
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
      async clearFlight(uid) { const all = load(); save(all.filter(x => x.flight_uid !== uid)); all.filter(x => x.flight_uid === uid).forEach(o => { fire('DELETE', null, o); emit('DELETE', null, o); }); },
      subscribe(uid, onChange) {
        const f = (t, n, o) => { const r = n || o; if (r && r.flight_uid === uid) onChange(t, n, o); };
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
