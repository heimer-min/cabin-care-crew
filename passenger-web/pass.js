// CABIN CARE · (시연 브랜치) QR 웹 첫 화면 — 탑승권 (UI_SPEC 7.5)
// QR에 기체 번호가 있으면 요청 흐름 대신 탑승권을 먼저 보여 준다. 비행이 시작되면(운항 중) [기내 서비스 요청]이 켜진다.
// app.js 가 운항 상태가 바뀔 때 BoardingPass.refresh(), 언어가 바뀔 때 BoardingPass.render() 를 부른다.
(function () {
  const $ = s => document.querySelector(s);
  const API = window.CabinAPI;
  const L = window.I18N;
  const esc = API.esc;

  // 탑승권 문구 (7개 언어, 한국어가 기준)
  const TEXT = {
    ko: { pass: 'BOARDING PASS', first: 'FIRST CLASS', prestige: 'PRESTIGE CLASS', flight: '편명', date: '날짜', name: '탑승객 이름', seat: '좌석', pnr: '예약번호',
      sched: '출발 예정', active: '운항 중', hint: '✨ 카드를 손가락으로 움직여 보세요', request: '🛎️ 기내 서비스 요청', wait: '비행이 시작되면 기내 서비스를 요청할 수 있습니다.',
      back: '← 탑승권', dur: (h, m) => `${h}시간 ${m}분`, city: { ICN: '인천', CDG: '파리/샤를 드골' } },
    en: { pass: 'BOARDING PASS', first: 'FIRST CLASS', prestige: 'PRESTIGE CLASS', flight: 'Flight', date: 'Date', name: 'Passenger', seat: 'Seat', pnr: 'Booking ref.',
      sched: 'Scheduled', active: 'In flight', hint: '✨ Move the card with your finger', request: '🛎️ Request in-flight service', wait: 'You can request in-flight service once the flight begins.',
      back: '← Boarding pass', dur: (h, m) => `${h}h ${m}m`, city: { ICN: 'Incheon', CDG: 'Paris-CDG' } },
    ja: { pass: 'BOARDING PASS', first: 'FIRST CLASS', prestige: 'PRESTIGE CLASS', flight: '便名', date: '日付', name: 'ご搭乗者名', seat: '座席', pnr: '予約番号',
      sched: '出発予定', active: '運航中', hint: '✨ カードを指で動かしてみてください', request: '🛎️ 機内サービスのリクエスト', wait: 'フライトが始まると機内サービスをリクエストできます。',
      back: '← 搭乗券', dur: (h, m) => `${h}時間${m}分`, city: { ICN: '仁川', CDG: 'パリ/シャルル・ド・ゴール' } },
    zh: { pass: 'BOARDING PASS', first: 'FIRST CLASS', prestige: 'PRESTIGE CLASS', flight: '航班', date: '日期', name: '乘客姓名', seat: '座位', pnr: '订座编号',
      sched: '计划出发', active: '飞行中', hint: '✨ 用手指移动卡片试试', request: '🛎️ 请求机上服务', wait: '航班开始后即可请求机上服务。',
      back: '← 登机牌', dur: (h, m) => `${h}小时${m}分`, city: { ICN: '仁川', CDG: '巴黎/戴高乐' } },
    fr: { pass: 'BOARDING PASS', first: 'FIRST CLASS', prestige: 'PRESTIGE CLASS', flight: 'Vol', date: 'Date', name: 'Passager', seat: 'Siège', pnr: 'Réf. réservation',
      sched: 'Prévu', active: 'En vol', hint: '✨ Faites bouger la carte avec le doigt', request: '🛎️ Demander un service à bord', wait: 'Vous pourrez demander un service à bord dès le début du vol.',
      back: "← Carte d'embarquement", dur: (h, m) => `${h} h ${m} min`, city: { ICN: 'Incheon', CDG: 'Paris-Charles de Gaulle' } },
    de: { pass: 'BOARDING PASS', first: 'FIRST CLASS', prestige: 'PRESTIGE CLASS', flight: 'Flug', date: 'Datum', name: 'Passagier', seat: 'Sitz', pnr: 'Buchungscode',
      sched: 'Geplant', active: 'Im Flug', hint: '✨ Bewegen Sie die Karte mit dem Finger', request: '🛎️ Bordservice anfordern', wait: 'Sobald der Flug beginnt, können Sie Bordservice anfordern.',
      back: '← Bordkarte', dur: (h, m) => `${h} Std. ${m} Min.`, city: { ICN: 'Incheon', CDG: 'Paris-Charles de Gaulle' } },
    es: { pass: 'BOARDING PASS', first: 'FIRST CLASS', prestige: 'PRESTIGE CLASS', flight: 'Vuelo', date: 'Fecha', name: 'Pasajero', seat: 'Asiento', pnr: 'Código de reserva',
      sched: 'Programado', active: 'En vuelo', hint: '✨ Mueve la tarjeta con el dedo', request: '🛎️ Solicitar servicio a bordo', wait: 'Podrás solicitar servicio a bordo cuando comience el vuelo.',
      back: '← Tarjeta de embarque', dur: (h, m) => `${h} h ${m} min`, city: { ICN: 'Incheon', CDG: 'París-Charles de Gaulle' } },
  };
  const T = () => TEXT[L.lang] || TEXT.ko;

  const params = new URLSearchParams(location.search);
  const tail = (params.get('tail') || '').toUpperCase().replace(/[^A-Z0-9-]/g, '').slice(0, 10);
  const seat = (params.get('seat') || '').toUpperCase().replace(/\s/g, '');
  if (!tail) { const b = $('#toPass'); if (b) b.classList.add('hidden'); return; } // 기체 번호가 없는 QR(예전 주소)은 탑승권 없이 지금 흐름 그대로

  let flight = null; // 운항 중 또는 예정 운항편
  let info = null; // demo_seats {passenger_name, pnr}
  let tz = {};
  let showing = true;

  // 1–2열 일등석, 7–12열 프레스티지, 나머지 일반석 (cabin_layout.dart 와 같은 구분)
  const row = parseInt(seat, 10) || 99;
  const cabin = row <= 2 ? 'first' : row <= 12 ? 'prestige' : 'economy';

  function time(iso, code) {
    if (!iso) return '--:--';
    try {
      return new Intl.DateTimeFormat('en-GB', { timeZone: tz[code] || 'Asia/Seoul', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' }).format(new Date(iso));
    } catch { return '--:--'; }
  }
  function duration(a, b) {
    if (!a || !b) return '';
    const min = Math.round((new Date(b) - new Date(a)) / 60000);
    return T().dur(Math.floor(min / 60), min % 60);
  }
  function date() {
    const [y, m, d] = ((flight && flight.flight_date) || '').split('-').map(Number);
    return m ? L.dateW(y, m, d) : '—';
  }

  function render() {
    const t = T();
    const box = $('#passView');
    if (!box) return;
    const f = flight || {};
    const active = !!window.FLIGHT_ROW_ACTIVE;
    const prem = cabin !== 'economy';
    const kind = cabin === 'first' ? t.first : cabin === 'prestige' ? t.prestige : t.pass;
    const city = c => esc((t.city && t.city[c]) || c || '');
    box.innerHTML = `
      <div class="bp-stage"><div class="bp ${prem ? 'bp-prem' : 'bp-eco'}" id="bpCard">
        <div class="bp-sheen"></div>
        <div class="bp-top"><span class="bp-brand">CABIN CARE <i>✦</i> <small>${esc(kind)}</small></span>
          <span class="bp-pill ${active ? 'on' : ''}">${active ? '<b></b>' : ''}${esc(active ? t.active : t.sched)}</span></div>
        <div class="bp-route">
          <div><div class="bp-code">${esc(f.origin || '---')}</div><div class="bp-city">${city(f.origin)}</div><div class="bp-time">${time(f.dep_time, f.origin)}</div></div>
          <div class="bp-mid"><div class="bp-line"><span>✈</span></div><div class="bp-dur">${esc(duration(f.dep_time, f.arr_time))}</div></div>
          <div class="bp-r"><div class="bp-code">${esc(f.destination || '---')}</div><div class="bp-city">${city(f.destination)}</div><div class="bp-time">${time(f.arr_time, f.destination)}</div></div>
        </div>
        <div class="bp-dots"></div>
        <div class="bp-grid">
          <div><small>${esc(t.flight)}</small><b>${esc(f.flight_no || '—')}</b></div>
          <div><small>${esc(t.date)}</small><b>${esc(date())}</b></div>
          <div><small>${esc(t.name)}</small><b class="bp-name">${esc((info && info.passenger_name) || '—')}</b></div>
          <div><small>${esc(t.seat)}</small><b class="bp-seat">${esc(seat || '—')}</b></div>
        </div>
        <div class="bp-dots"></div>
        <div class="bp-foot"><span><small>${esc(t.pnr)}</small>${prem ? '<em>PRIORITY</em>' : ''}</span><b>${esc((info && info.pnr) || '—')}</b></div>
      </div></div>
      <p class="bp-hint">${esc(t.hint)}</p>
      <button type="button" class="primary bp-go" id="bpGo" ${active ? '' : 'disabled'}>${esc(t.request)}</button>
      <p class="bp-wait ${active ? 'hidden' : ''}">${esc(t.wait)}</p>`;
    $('#bpGo').onclick = () => show(false);
    const back = $('#toPass');
    if (back) back.textContent = t.back;
    tilt($('#bpCard'));
  }

  // 카드를 손가락으로 끌면 기울고 흰 반사광이 따라감 (최대 12°), 놓으면 제자리
  function tilt(card) {
    if (!card || matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    let start = null;
    const set = (x, y) => {
      card.style.transform = `rotateY(${x * 12}deg) rotateX(${-y * 12}deg)`;
      card.style.setProperty('--sx', `${50 + x * 45}%`);
      card.style.setProperty('--sy', `${50 + y * 45}%`);
    };
    card.addEventListener('pointerdown', e => { start = [e.clientX, e.clientY]; card.setPointerCapture(e.pointerId); card.classList.add('drag'); });
    card.addEventListener('pointermove', e => {
      if (!start) return;
      const w = card.offsetWidth * 0.35, h = card.offsetHeight * 0.35;
      set(Math.max(-1, Math.min(1, -(e.clientX - start[0]) / w)), Math.max(-1, Math.min(1, -(e.clientY - start[1]) / h)));
    });
    const end = () => { start = null; card.classList.remove('drag'); set(0, 0); };
    card.addEventListener('pointerup', end);
    card.addEventListener('pointercancel', end);
  }

  function show(pass) {
    showing = pass;
    document.body.classList.toggle('pass-mode', pass);
    window.scrollTo(0, 0);
  }

  async function refresh() {
    window.FLIGHT_ROW_ACTIVE = typeof FLIGHT_ROW !== 'undefined' && !!FLIGHT_ROW; // app.js: 운항 중인 운항편
    try {
      flight = await API.boardingFlight(tail);
      const codes = [flight && flight.origin, flight && flight.destination].filter(Boolean);
      if (codes.length && codes.some(c => !tz[c])) tz = { ...tz, ...(await API.airportTz(codes)) };
    } catch (e) { console.error(e); }
    // 비행이 끝나면(요청 불가) 요청 화면에 있던 승객도 탑승권으로 돌려보냄
    if (!window.FLIGHT_ROW_ACTIVE && !showing) show(true);
    render();
  }

  window.BoardingPass = { refresh, render };
  document.body.classList.add('pass-mode');
  const back = $('#toPass');
  if (back) back.onclick = () => show(true);
  (async () => {
    if (seat) info = await API.demoSeat(seat);
    render();
  })();
  refresh();
})();
