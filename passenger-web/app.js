// CABIN CARE · 고객(승객) 화면
const $ = s => document.querySelector(s);
const API = window.CabinAPI;
const esc = API.esc;
const L = window.I18N; // 다국어 (i18n.js) — 서버로 보내는 값은 한국어 그대로, 화면 글자만 번역

const SERVICES = [
  ['drink', '☕', '음료 및 다과', '물·주스·커피 등', ['생수', '탄산음료', '주스', '커피', '차', '기타 음료']],
  ['comfort', '🛏️', '편의용품', '담요·베개 등', ['담요', '베개', '안대', '귀마개', '기타 용품']],
  ['meal', '🍽️', '기내식 문의', '메뉴 및 식사 문의', ['제공 메뉴 문의', '식사 시점 문의', '메뉴 변경 가능 여부', '알레르기 문의', '기타 식사 문의']],
  ['duty', '🛍️', '면세품 문의', '상품 및 재고 문의', ['상품 정보', '재고 여부', '가격 문의', '구매 절차', '기타 문의']],
  ['other', '💬', '기타 요청', '그 외 필요한 사항', ['좌석·시설 문의', '기내 환경 문의', '서비스 문의', '기타']],
];
// [식사 차수, 종류, 메뉴명, 주요 재료, 알레르기 유발 성분] — 시연용 예시 정보
const MEALS = [
  ['첫 번째 식사', '한식', '비빔밥',
    ['쌀밥', '소고기 볶음', '고사리', '도라지', '콩나물', '시금치', '애호박', '달걀 프라이', '고추장', '참기름'],
    ['쇠고기', '대두', '밀', '난류(달걀)']],
  ['첫 번째 식사', '양식', '소고기 스튜(굴라시)와 으깬 감자',
    ['소고기', '양파', '파프리카', '토마토', '마늘', '감자', '버터', '우유', '생크림'],
    ['쇠고기', '토마토', '우유', '밀']],
  ['첫 번째 식사', '아시아식', '두부커리와 쌀밥',
    ['두부', '감자', '당근', '양파', '코코넛 밀크', '카레 소스', '쌀밥'],
    ['대두', '밀']],
  ['두 번째 식사', '한식', '잡채밥',
    ['당면', '돼지고기', '시금치', '당근', '양파', '목이버섯', '간장', '참기름', '쌀밥'],
    ['돼지고기', '대두', '밀']],
  ['두 번째 식사', '중식', '블랙빈소스의 소고기 요리와 달걀 볶음밥',
    ['소고기', '피망', '양파', '마늘', '블랙빈 소스(발효 검은콩)', '달걀', '쌀밥', '대파'],
    ['쇠고기', '대두', '밀', '난류(달걀)']],
];
const SEAT_RE = /^[1-9][0-9]{0,2}[A-Z]$/;
// 수량을 고르는 서비스 (문의 성격의 서비스는 수량 없음)
const HAS_QTY = ['drink', 'comfort'];

// ---------- QR 파라미터: ?tail=HL8250&seat=45A ----------
// 좌석 QR에는 실제 비행기(기체 번호)와 좌석만 들어 있다. 오늘 어떤 편명으로 운항하는지는
// 승무원이 앱에서 '비행 시작'을 누를 때 서버에 연결되고, 웹은 그 운항편을 찾아 쓴다.
const params = new URLSearchParams(location.search);
const TAIL = (params.get('tail') || '').toUpperCase().replace(/[^A-Z0-9-]/g, '').slice(0, 10);
const qrSeat = (params.get('seat') || '').toUpperCase().replace(/\s/g, '');
const seatFromQr = SEAT_RE.test(qrSeat);
if (seatFromQr) $('#seat').value = qrSeat;
let FLIGHT_ROW = null; // 지금 운항 중인 운항편 {id: 'KE901-20261112', flight_no, flight_date, tail_no, status}
let flightChecked = false; // 서버에 한 번 확인했는지

function flightDateText(f) {
  const [, m, d] = (f.flight_date || '').split('-').map(Number);
  return m ? L.date(m, d) : '';
}
function renderFlight() {
  const chip = $('#seatChip');
  const seat = SEAT_RE.test(qrSeat) ? ` · ${L.t('seatWord')} ${qrSeat}` : '';
  chip.textContent = FLIGHT_ROW ? `✈ ${FLIGHT_ROW.flight_no} · ${flightDateText(FLIGHT_ROW)}${seat}`
    : flightChecked ? `✈${seat ? seat.replace(' · ', ' ') : ' ' + L.t('fNoSeat')}` : `✈ ${L.t('fChecking')}${seat}`;
  chip.classList.remove('hidden');
  const off = !FLIGHT_ROW;
  $('#tiles').classList.toggle('off', off);
  $('#noFlight').classList.toggle('hidden', !off || !flightChecked);
  $('#noFlightText').textContent = L.t(!TAIL ? 'noTail' : 'noFlight');
}


// ---------- 상태 ----------
let type = null, opt = '', qty = 1, mealChoice = '', mealIdx = -1, draft = null, justSentId = null, sentTimer = null;

function buildTiles() {
  $('#tiles').innerHTML = SERVICES.map(d => { const t = L.svc(d[0]);
    return `<button class="tile" data-type="${d[0]}"><span class="emoji">${d[1]}</span><b>${esc(t[0])}</b><small>${esc(t[1])}</small></button>`; }).join('');
}
function mealName(i) { return L.meal(i)[0] || MEALS[i][2]; }
// 메뉴 카드: 위(사진·이름)를 누르면 선택, 아래 '요리 소개·재료'를 누르면 소개·재료·알레르기 정보
function buildMeals() {
  $('#mealGrid').innerHTML = MEALS.map((m, i) =>
    `<div class="meal-item" data-item="${i}"><button type="button" class="meal-card" data-meal="${i}" aria-pressed="false"><img src="img/meal-${i}.webp" alt="${esc(mealName(i))}"><span class="meal-meta"><span class="meal-tag">${esc(L.term(m[0]))} · ${esc(L.term(m[1]))}</span><strong>${esc(mealName(i))}</strong></span><span class="meal-check">${esc(L.t('mealPick'))}</span></button><button type="button" class="meal-info-btn" data-info="${i}">${esc(L.t('mealInfo'))}</button></div>`).join('');
  selectMeal(mealIdx);
}

let curStep = 1;
function show(n, keepScroll) {
  curStep = n;
  for (let i = 1; i <= 3; i++) $('#p' + i).classList.toggle('hidden', i !== n);
  // 진행 표시 (누를 수 없는 막대)
  $('#stepName').textContent = L.t('step')[n - 1];
  $('#stepCount').textContent = L.t('stepCount', { n });
  $('#stepFill').style.width = (n / 3 * 100) + '%';
  if (n !== 1) $('#sentBanner').classList.add('hidden');
  $('#myBox').classList.toggle('hidden', n !== 1 || !myRows.length);
  if (!keepScroll) window.scrollTo(0, 0);
}

$('#tiles').onclick = e => {
  const b = e.target.closest('[data-type]'); if (!b || !FLIGHT_ROW) return;
  type = SERVICES.find(d => d[0] === b.dataset.type);
  opt = ''; mealChoice = ''; qty = 1;
  selectMeal(-1);
  $('#mealPanel').classList.toggle('hidden', type[0] !== 'meal');
  $('#quantity').textContent = qty;
  $('#qtyBox').classList.toggle('hidden', !HAS_QTY.includes(type[0]));
  renderOptions();
  show(2);
};
function renderOptions() {
  if (!type) return;
  $('#heading').textContent = L.svc(type[0])[0];
  $('#options').innerHTML = type[4].map(x => `<button type="button" class="option${x === opt ? ' active' : ''}" data-option="${x}">${esc(L.opt(x))}</button>`).join('');
}
function selectMeal(i) {
  mealIdx = i;
  mealChoice = i >= 0 ? MEALS[i][0] + ' · ' + MEALS[i][2] : '';
  document.querySelectorAll('.meal-item').forEach(x => {
    const yes = +x.dataset.item === i;
    x.classList.toggle('selected', yes);
    x.querySelector('.meal-card').setAttribute('aria-pressed', String(yes));
  });
}
$('#mealGrid').onclick = e => {
  const info = e.target.closest('[data-info]');
  if (info) { openMealInfo(+info.dataset.info); return; }
  const b = e.target.closest('[data-meal]');
  if (b) selectMeal(+b.dataset.meal);
};

// ---------- 기내식 재료·알레르기 정보 (아래에서 올라오는 창) ----------
let infoIndex = -1;
function openMealInfo(i) {
  infoIndex = i;
  renderMealInfo();
  $('#mealInfoImg').src = `img/meal-${i}.webp`;
  $('#mealInfo').showModal();
}
function renderMealInfo() {
  const i = infoIndex, m = MEALS[i];
  $('#mealInfoImg').alt = mealName(i);
  $('#mealInfoTag').textContent = `${L.term(m[0])} · ${L.term(m[1])}`;
  $('#mealInfoName').textContent = mealName(i);
  // 한국어가 아니면 한국어 원래 이름도 함께 (승무원과 이야기할 때 도움)
  $('#mealInfoOrig').textContent = m[2];
  $('#mealInfoOrig').classList.toggle('hidden', !L.meal(i)[0]);
  $('#mealInfoAbout').textContent = L.meal(i)[1];
  $('#mealInfoIngredients').innerHTML = m[3].map(x => `<span class="chip">${esc(L.term(x))}</span>`).join('');
  $('#mealInfoAllergens').innerHTML = m[4].map(x => `<span class="chip warn">${esc(L.term(x))}</span>`).join('');
}
$('#mealInfoClose').onclick = () => $('#mealInfo').close();
$('#mealInfoPick').onclick = () => { selectMeal(infoIndex); $('#mealInfo').close(); };
// 바깥(어두운 부분)을 눌러도 닫힘
$('#mealInfo').onclick = e => { if (e.target === $('#mealInfo')) $('#mealInfo').close(); };
$('#options').onclick = e => {
  const b = e.target.closest('[data-option]'); if (!b) return;
  opt = b.dataset.option;
  document.querySelectorAll('.option').forEach(x => x.classList.toggle('active', x === b));
};
$('#minus').onclick = () => $('#quantity').textContent = qty = Math.max(1, qty - 1);
$('#plus').onclick = () => $('#quantity').textContent = qty = Math.min(10, qty + 1);
$('#back1').onclick = () => show(1);
$('#back2').onclick = () => show(2);

function receiptText(r) {
  const f = FLIGHT_ROW || { flight_no: r.flight };
  const t = k => L.t(k);
  return `${t('rFlight')}: ${f.flight_no}${FLIGHT_ROW ? ' (' + flightDateText(FLIGHT_ROW) + ')' : ''}\n${t('rSeat')}: ${r.seat}\n${t('rSvc')}: ${L.svc(r.category)[0]}\n${t('rItem')}: ${L.opt(r.item)}` +
    (r.meal ? `\n${t('rMeal')}: ${mealName(mealIdx)}` : '') + (HAS_QTY.includes(r.category) ? `\n${t('rQty')}: ${r.quantity}` : '') +
    `\n${t('rNote')}: ${r.note || t('rNone')}`;
}

$('#reviewBtn').onclick = () => {
  const seat = $('#seat').value.trim().toUpperCase().replace(/\s/g, '');
  if (!opt) { alert(L.t('aOpt')); return; }
  if (type[0] === 'meal' && !mealChoice) { alert(L.t('aMeal')); $('#mealPanel').scrollIntoView({ behavior: 'smooth' }); return; }
  if (!SEAT_RE.test(seat)) { alert(L.t('aSeat')); $('#seat').focus(); return; }
  $('#seat').value = seat;
  draft = {
    tail_no: TAIL, seat, category: type[0], category_label: type[2], item: opt,
    meal: type[0] === 'meal' ? mealChoice : null, quantity: HAS_QTY.includes(type[0]) ? qty : 1, note: $('#note').value.trim() || null,
  };
  $('#review').textContent = receiptText(draft);
  show(3);
};

$('#register').onclick = async () => {
  const btn = $('#register');
  btn.disabled = true; btn.textContent = L.t('sending');
  try {
    const row = await API.create(draft);
    saveMyId(row.id);
    upsertMine(row);
    resetForm();
    // 처음 화면으로 돌아가 '전달됨' 안내 + 내 요청 목록(실시간 상태)을 함께 보여준다
    justSentId = row.id;
    show(1);
    renderMine();
    $('#sentText').textContent = `${L.svc(row.category)[0]} · ${L.opt(row.item)}${row.quantity > 1 ? ' ×' + row.quantity : ''}`;
    $('#sentBanner').classList.remove('hidden');
    clearTimeout(sentTimer);
    sentTimer = setTimeout(() => { $('#sentBanner').classList.add('hidden'); justSentId = null; renderMine(); }, 6000);
  } catch (err) {
    console.error(err);
    if (String(err && err.message).includes('NO_ACTIVE_FLIGHT')) {
      // 그 사이 비행이 종료됨
      await loadFlight();
      alert(L.t('aGone'));
      show(1);
    } else {
      alert(L.t('aFail'));
    }
  } finally {
    btn.disabled = false; btn.textContent = L.t('register');
  }
};
function resetForm() {
  type = null; opt = ''; qty = 1; mealChoice = ''; mealIdx = -1; draft = null;
  if (!SEAT_RE.test(qrSeat)) $('#seat').value = '';
  $('#note').value = '';
}

// ---------- 내 요청 (실시간 상태) ----------
// 이 기기에서 보낸 요청 id — 운항편마다 따로 보관
let MY_KEY = 'cabin-care-my-ids:none';
let myRows = [];
function myIds() { try { return JSON.parse(localStorage.getItem(MY_KEY) || '[]'); } catch { return []; } }
function saveMyId(id) { try { localStorage.setItem(MY_KEY, JSON.stringify([id, ...myIds()].slice(0, 20))); } catch {} }
function forgetMyId(id) { try { localStorage.setItem(MY_KEY, JSON.stringify(myIds().filter(x => x !== id))); } catch {} }
function upsertMine(row) {
  const i = myRows.findIndex(r => r.id === row.id);
  if (i >= 0) myRows[i] = row; else myRows.unshift(row);
}

// ---------- 요청 취소 (승무원이 확인하기 전, '접수됨'일 때만) ----------
async function cancelRequest(id) {
  const r = myRows.find(x => x.id === id);
  if (!r || r.status !== 'pending') return;
  if (!confirm(L.t('cancelAsk', { x: `${L.svc(r.category)[0]} · ${L.opt(r.item)}` }))) return;
  let done = false;
  try { done = await API.cancel(id); } catch (e) {
    console.error(e);
    alert(L.t('aCancelFail'));
    return;
  }
  if (!done) {
    // 그 사이 승무원이 확인함 → 최신 상태로 갱신
    try { (await API.getMany([id])).forEach(upsertMine); } catch {}
    renderMine();
    alert(L.t('aCancelLate'));
    return;
  }
  forgetMyId(id);
  myRows = myRows.filter(x => x.id !== id);
  renderMine();
}
$('#myBox').onclick = e => {
  const b = e.target.closest('[data-cancel]');
  if (b) cancelRequest(b.dataset.cancel);
};

// 가장 최근 요청 1개만 보이고, 버튼을 누르면 나머지가 아래로 펼쳐진다
let myOpen = false;
$('#myToggle').onclick = () => { myOpen = !myOpen; renderMine(); };
// 완료된 요청을 이 기기의 목록에서 지운다 (서버·승무원 화면은 그대로)
$('#clearDone').onclick = () => {
  const done = myRows.filter(r => r.status === 'done').map(r => r.id);
  done.forEach(forgetMyId);
  myRows = myRows.filter(r => r.status !== 'done');
  if (myRows.length <= 1) myOpen = false;
  renderMine();
};

const timeText = iso => new Date(iso).toLocaleTimeString(L.locale(), { hour: '2-digit', minute: '2-digit' });
function myItem(r) {
  return `
    <div class="my-item${r.id === justSentId ? ' just' : ''}">
      <div><b>${esc(L.svc(r.category)[0])} · ${esc(L.opt(r.item))}</b>${r.quantity > 1 ? ' ×' + r.quantity : ''}<br>
      <small>${esc(r.seat)} · ${timeText(r.created_at)}${r.handled_by ? ' · ' + L.t('by') + ' ' + esc(r.handled_by) : ''}</small></div>
      <div class="my-side">
        <span class="badge s-${r.status}">${L.status(r.status)}</span>
        ${r.status === 'pending' ? `<button type="button" class="link-btn" data-cancel="${esc(r.id)}">${esc(L.t('cancel'))}</button>` : ''}
      </div>
    </div>`;
}
function renderMine() {
  const rest = myRows.slice(1);
  $('#myList').innerHTML = myRows.slice(0, 1).map(myItem).join('');
  $('#myMoreList').innerHTML = rest.map(myItem).join('');
  const more = $('#myMore');
  more.classList.toggle('open', myOpen && rest.length > 0);
  more.style.maxHeight = myOpen && rest.length ? more.scrollHeight + 'px' : '0px';
  const t = $('#myToggle');
  t.classList.toggle('hidden', !rest.length);
  t.textContent = myOpen ? L.t('moreOpen') : L.t('moreClosed', { n: rest.length });
  t.setAttribute('aria-expanded', String(myOpen));
  $('#clearDone').classList.toggle('hidden', !myRows.some(r => r.status === 'done'));
  $('#myBox').classList.toggle('hidden', !myRows.length || $('#p1').classList.contains('hidden'));
}

function onChange(t, n, o) {
  if (t === 'DELETE') { myRows = myRows.filter(r => r.id !== (o && o.id)); renderMine(); return; }
  if (!n || !myIds().includes(n.id)) return;
  const prev = myRows.find(r => r.id === n.id);
  upsertMine(n);
  renderMine();
  if (prev && prev.status !== n.status && navigator.vibrate) navigator.vibrate(150);
}

// ---------- 언어 ----------
function setText(sel, key, html) { const e = $(sel); if (e) e[html ? 'innerHTML' : 'textContent'] = L.t(key); }
function applyLang() {
  document.title = L.t('title');
  setText('.hero h1', 'h1', 1); setText('.hero p', 'hero', 1);
  setText('#sentTitle', 'sent'); setText('#sentBanner small', 'sentSub'); setText('#clearDone', 'clearDone');
  setText('#p1 h2', 's1h'); setText('#p1 .desc', 's1d'); setText('#retryFlight', 'retry');
  $('#p1 .alert:last-child').innerHTML = L.t('emergency');
  setText('#p2 > .desc', 's2d');
  setText('.meal-title', 'mealTitle'); setText('.meal-panel > .desc', 'mealDesc'); setText('.meal-caption', 'mealCaption');
  setText('#lblAbout', 'sheetAbout'); setText('#lblIng', 'sheetIng'); setText('#lblAll', 'sheetAll');
  setText('.sheet-note', 'sheetNote'); setText('#mealInfoPick', 'sheetPick'); setText('#mealInfoClose', 'close');
  setText('.panel b', 'optLabel'); setText('#qtyBox label', 'qtyLabel');
  $('#minus').setAttribute('aria-label', L.t('qtyMinus')); $('#plus').setAttribute('aria-label', L.t('qtyPlus'));
  setText('label[for=seat]', 'seatLabel'); $('#seat').placeholder = L.t('seatPh');
  setText('#seatHelp', seatFromQr ? 'seatHelpQr' : 'seatHelp');
  setText('label[for=note]', 'noteLabel'); $('#note').placeholder = L.t('notePh');
  setText('#noteWarn', 'noteWarn'); $('#noteWarn').classList.toggle('hidden', L.lang === 'ko');
  setText('#reviewBtn', 'review'); setText('#back1', 'back1');
  setText('#p3 h2', 'p3h'); setText('#p3 .desc', 'p3d'); setText('#back2', 'back2');
  setText('#sendNote', API.mode === 'server' ? 'sendNote' : 'sendNoteLocal');
  $('#register').textContent = L.t('register');
  const tag = $('#modeTag');
  setText('.foot', 'foot', 1);
  $('.foot').appendChild(tag);
  tag.textContent = L.t(API.mode === 'server' ? 'modeServer' : 'modeLocal');
  buildTiles(); buildMeals(); renderOptions();
  $('#tiles').classList.toggle('off', !FLIGHT_ROW);
  show(curStep, true);
  if (draft) $('#review').textContent = receiptText(draft);
  if ($('#mealInfo').open) renderMealInfo();
  renderFlight(); renderMine();
  $('#langSel').value = L.lang;
}
$('#langSel').innerHTML = L.LANGS.map(l => `<option value="${l[0]}">${l[1]}</option>`).join('');
$('#langSel').onchange = e => { L.set(e.target.value); applyLang(); };

// ---------- 시작: 기체 번호로 운항 중인 운항편 찾기 ----------
let unsubRequests = null;
async function loadFlight() {
  let f = null;
  if (TAIL) {
    try { f = await API.activeFlight(TAIL); } catch (e) { console.error(e); }
  }
  const changed = (f && f.id) !== (FLIGHT_ROW && FLIGHT_ROW.id);
  FLIGHT_ROW = f;
  flightChecked = true;
  renderFlight();
  if (!changed) return;
  // 운항편이 바뀌면 내 요청 목록·실시간 구독도 그 운항편으로
  if (unsubRequests) { unsubRequests(); unsubRequests = null; }
  MY_KEY = 'cabin-care-my-ids:' + (f ? f.id : 'none');
  myRows = [];
  if (f) {
    try { myRows = await API.getMany(myIds()); } catch (e) { console.error(e); }
    unsubRequests = API.subscribe(f.id, onChange, refreshMine);
  }
  renderMine();
}
$('#retryFlight').onclick = loadFlight;

// 내 요청 상태를 서버에서 다시 받아 옴 (연결이 끊긴 동안 바뀐 상태 보충)
async function refreshMine() {
  if (!FLIGHT_ROW) return;
  try { (await API.getMany(myIds())).forEach(upsertMine); renderMine(); } catch (e) { console.error(e); }
}

// 휴대폰 화면을 다시 켜거나 다른 앱에서 돌아오면 운항 상태·내 요청을 다시 확인
// (모바일 브라우저는 백그라운드에서 실시간 연결을 멈춰, 그 사이 '비행 시작'을 놓칠 수 있음)
document.addEventListener('visibilitychange', () => {
  if (document.visibilityState === 'visible') { loadFlight(); refreshMine(); }
});
window.addEventListener('online', () => { loadFlight(); refreshMine(); });

(async () => {
  applyLang();
  await loadFlight();
  // 승무원이 비행을 시작·종료하면 바로 반영
  if (TAIL) API.watchFlight(TAIL, loadFlight);
})();
