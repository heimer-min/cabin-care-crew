// CABIN CARE · 고객(승객) 화면
const $ = s => document.querySelector(s);
const API = window.CabinAPI;
const esc = API.esc;
const L = window.I18N; // 다국어 (i18n.js) — 서버로 보내는 값은 한국어 그대로, 화면 글자만 번역
// 기능 스위치 (flags.js — tool/use_type.dart가 config/types/*.json에서 만듦). 화면 '입구'에서만 확인할 것
const FLAGS = window.CABIN_FLAGS || { buildType: '기본', features: {} };
const featureOn = name => FLAGS.features[name] === true;
document.documentElement.dataset.buildType = FLAGS.buildType;
console.info('[CABIN CARE] 구성:', FLAGS.buildType, FLAGS.features);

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

// 운항편 출발일 (요일까지). 운항편이 없으면 오늘 날짜
function flightDateText(f) {
  const [y, m, d] = ((f && f.flight_date) || '').split('-').map(Number);
  if (m) return L.dateW(y, m, d);
  const t = new Date();
  return L.dateW(t.getFullYear(), t.getMonth() + 1, t.getDate());
}
function renderFlight() {
  const chip = $('#seatChip');
  const seat = SEAT_RE.test(qrSeat) ? ` · ${L.t('seatWord')} ${qrSeat}` : '';
  chip.textContent = FLIGHT_ROW ? `✈ ${FLIGHT_ROW.flight_no} · ${flightDateText(FLIGHT_ROW)}${seat}`
    : flightChecked ? `✈ ${flightDateText(null)}${seat || ' · ' + L.t('fNoSeat')}` : `✈ ${L.t('fChecking')}${seat}`;
  chip.classList.remove('hidden');
  const off = !FLIGHT_ROW;
  $('#tiles').classList.toggle('off', off);
  $('#noFlight').classList.toggle('hidden', !off || !flightChecked);
  $('#noFlightText').textContent = L.t(!TAIL ? 'noTail' : 'noFlight');
}


// ---------- 상태 ----------
let type = null, mealChoice = '', mealIdx = -1, draft = null, justSentId = null, sentTimer = null;
// 품절·제공 중단 (서비스 고르기를 열 때마다 새로 받음, v4 5단계)
let OFF = { items: new Set(), meals: new Set() };
const isOff = (cat, x) => OFF.items.has(cat + '|' + x);
const mealOff = i => OFF.meals.has(MEALS[i][0] + ' · ' + MEALS[i][2]);
async function loadOff() { try { OFF = await API.unavailable(); } catch (e) { console.error(e); } }
// 지금 서비스 안에서 고른 항목 { 항목: 수량 } — 음료·편의용품은 항목마다 수량, 문의 서비스는 고르면 1
let picks = {};
// 담은 요청: [{category, category_label, item, quantity, meal, mealIdx}] — mealIdx는 화면 번역용(서버로 보내지 않음)
let cart = [];
const MAX_LINES = 10;

function buildTiles() {
  $('#tiles').innerHTML = SERVICES.map(d => { const t = L.svc(d[0]);
    return `<button class="tile" data-type="${d[0]}"><span class="emoji">${d[1]}</span><b>${esc(t[0])}</b><small>${esc(t[1])}</small><span class="tile-count hidden"></span></button>`; }).join('');
  renderTileCounts();
}
// 담은 항목이 있는 서비스 타일에 담은 수량 합 배지
function renderTileCounts() {
  document.querySelectorAll('.tile').forEach(t => {
    const n = cart.filter(l => l.category === t.dataset.type).reduce((a, l) => a + l.quantity, 0);
    const c = t.querySelector('.tile-count');
    c.textContent = n; c.classList.toggle('hidden', !n);
  });
}
function mealName(i) { return L.meal(i)[0] || MEALS[i][2]; }
// 메뉴 카드: 위(사진·이름)를 누르면 선택, 아래 '요리 소개·재료'를 누르면 소개·재료·알레르기 정보
function buildMeals() {
  $('#mealGrid').innerHTML = MEALS.map((m, i) =>
    `<div class="meal-item${mealOff(i) ? ' off' : ''}" data-item="${i}"><button type="button" class="meal-card" data-meal="${i}" aria-pressed="false"${mealOff(i) ? ' disabled' : ''}>${mealOff(i) ? `<span class="meal-off">${esc(L.t('mealOff'))}</span>` : ''}<img src="img/meal-${i}.webp" alt="${esc(mealName(i))}"><span class="meal-meta"><span class="meal-tag">${esc(L.term(m[0]))} · ${esc(L.term(m[1]))}</span><strong>${esc(mealName(i))}</strong></span><span class="meal-check">${esc(L.t('mealPick'))}</span></button><button type="button" class="meal-info-btn" data-info="${i}">${esc(L.t('mealInfo'))}</button></div>`).join('');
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
  if (n === 3) renderReview();
  $('#myBox').classList.toggle('hidden', n !== 1 || !myRows.length);
  if (!keepScroll) window.scrollTo(0, 0);
}

$('#tiles').onclick = async e => {
  const b = e.target.closest('[data-type]'); if (!b || !FLIGHT_ROW) return;
  await loadOff(); // 그 사이 바뀐 품절 반영
  type = SERVICES.find(d => d[0] === b.dataset.type);
  // 이미 담은 서비스면 담은 수량·선택·메뉴를 그대로 채워서 보여 준다 (고친 대로 바뀜)
  const mine = cart.filter(l => l.category === type[0]);
  picks = Object.fromEntries(mine.map(l => [l.item, l.quantity]));
  for (const x of Object.keys(picks)) if (isOff(type[0], x)) delete picks[x]; // 품절된 건 풀어 둠
  const m = mine.find(l => l.mealIdx >= 0 && !mealOff(l.mealIdx));
  if (type[0] === 'meal') buildMeals();
  selectMeal(m ? m.mealIdx : -1);
  $('#mealPanel').classList.toggle('hidden', type[0] !== 'meal');
  renderOptions();
  show(2);
};
// 음료·편의용품: 항목마다 '이름 − 수량 +' 줄 / 문의 서비스: 여러 개 선택하는 옵션 버튼
function renderOptions() {
  if (!type) return;
  $('#heading').textContent = L.svc(type[0])[0];
  const withQty = HAS_QTY.includes(type[0]);
  $('#p2 > .desc').textContent = L.t(withQty ? 's2dQty' : 's2dMulti');
  $('#options').classList.toggle('rows', withQty);
  $('#options').innerHTML = type[4].map(x => {
    const n = picks[x] || 0;
    if (withQty && isOff(type[0], x)) // 품절: 흐리게 + '품절', 누를 수 없음 (UI_SPEC 6.12)
      return `<div class="pick-row off" aria-disabled="true"><span class="pick-name">${esc(L.opt(x))}</span><span class="soldout">${esc(L.t('soldOut'))}</span></div>`;
    return withQty
      ? `<div class="pick-row${n ? ' on' : ''}"><button type="button" class="pick-name" data-add="${esc(x)}">${esc(L.opt(x))}</button>` +
        `<div class="qty"><button type="button" data-dec="${esc(x)}" aria-label="${esc(L.t('qtyMinus'))}"${n ? '' : ' disabled'}>−</button>` +
        `<output>${n}</output><button type="button" data-inc="${esc(x)}" aria-label="${esc(L.t('qtyPlus'))}"${n >= 10 ? ' disabled' : ''}>+</button></div></div>`
      : `<button type="button" class="option${n ? ' active' : ''}" data-option="${esc(x)}" aria-pressed="${!!n}">${n ? '✓ ' : ''}${esc(L.opt(x))}</button>`;
  }).join('');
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
  const b = e.target.closest('[data-option], [data-add], [data-inc], [data-dec]'); if (!b) return;
  const { option, add, inc, dec } = b.dataset;
  if (option !== undefined) picks[option] = picks[option] ? 0 : 1;          // 문의: 선택·해제
  else if (add !== undefined) picks[add] = picks[add] ? picks[add] : 1;     // 이름을 누르면 0 → 1
  else if (inc !== undefined) picks[inc] = Math.min(10, (picks[inc] || 0) + 1);
  else if (dec !== undefined) picks[dec] = Math.max(0, (picks[dec] || 0) - 1);
  renderOptions();
};

// ---------- 담은 요청 (한 번에 여러 항목) ----------
const svcEmoji = cat => (SERVICES.find(d => d[0] === cat) || ['', '💬'])[1];
const qtyText = q => q > 1 ? ' ×' + q : '';
// 한 줄: ☕ 음료 및 다과 · 커피 ×2
const lineText = l => `${svcEmoji(l.category)} ${L.svc(l.category)[0]} · ${L.opt(l.item)}${qtyText(l.quantity)}`;
const lineMeal = l => l.meal ? (l.mealIdx >= 0 ? MEALS[l.mealIdx][0] + ' · ' + mealName(l.mealIdx) : l.meal) : '';
// 서버의 requests_fill_summary 와 같은 규칙으로 요약 칸을 만든다 (로컬 시연 모드·예전 서버에서도 같은 모양이 되도록)
function summarize(lines) {
  const one = lines[0];
  if (lines.length === 1) return { category: one.category, category_label: one.category_label, item: one.item, quantity: one.quantity, meal: one.meal };
  const same = lines.every(l => l.category === one.category);
  let item = lines.map(l => l.item + qtyText(l.quantity)).join(' · ');
  if (item.length > 40) item = (one.item + qtyText(one.quantity)).slice(0, 30) + ` 외 ${lines.length - 1}개`;
  const meal = (lines.find(l => l.meal) || {}).meal || null;
  return { category: same ? one.category : 'mixed', category_label: same ? one.category_label : '여러 요청', item, quantity: 1, meal };
}

// 이 서비스에서 고른 대로 담은 요청을 바꾼다(이 서비스의 줄을 새로 고른 것으로 교체). 성공하면 true
function addToCart() {
  const cat = type[0];
  const chosen = type[4].filter(x => picks[x] > 0);   // 화면 순서대로
  const had = cart.some(l => l.category === cat);
  if (!chosen.length && !had) { alert(L.t('aOpt')); return false; }
  if (cat === 'meal' && chosen.length && !mealChoice) { alert(L.t('aMeal')); $('#mealPanel').scrollIntoView({ behavior: 'smooth' }); return false; }
  const lines = chosen.map(x => ({
    category: cat, category_label: type[2], item: x,
    quantity: HAS_QTY.includes(cat) ? picks[x] : 1,
    meal: cat === 'meal' ? mealChoice : null, mealIdx: cat === 'meal' ? mealIdx : -1,
  }));
  const others = cart.filter(l => l.category !== cat);
  if (others.length + lines.length > MAX_LINES) { alert(L.t('aCartFull')); return false; }
  // 원래 이 서비스가 있던 자리에 넣어 순서를 유지
  const at = had ? cart.findIndex(l => l.category === cat) : others.length;
  cart = [...others.slice(0, at), ...lines, ...others.slice(at)];
  type = null; picks = {}; mealChoice = ''; mealIdx = -1;
  renderCart();
  return true;
}
function removeLine(i) {
  cart.splice(i, 1);
  renderCart();
  if (!cart.length && curStep === 3) show(1);
  else if (curStep === 3) renderReview();
}
const cartLineHtml = (l, i) => `
  <div class="cart-line"><div><b>${esc(lineText(l))}</b>${l.meal ? `<small>↳ ${esc(lineMeal(l))}</small>` : ''}</div>
  <button type="button" class="link-btn" data-remove="${i}">${esc(L.t('remove'))}</button></div>`;
function renderCart() {
  $('#cartBox').classList.toggle('hidden', !cart.length);
  $('#cartHead').textContent = L.t('cartHead', { n: cart.length });
  $('#cartList').innerHTML = cart.map(cartLineHtml).join('');
  renderTileCounts();
}
function flashCart() {
  const box = $('#cartBox');
  box.classList.remove('flash'); void box.offsetWidth; box.classList.add('flash');
}
document.addEventListener('click', e => {
  const b = e.target.closest('[data-remove]');
  if (b) removeLine(+b.dataset.remove);
});

// p2 버튼: 담고 확인 / 담고 더 고르기 / 담지 않고 돌아가기
$('#reviewBtn').onclick = () => { if (addToCart()) show(cart.length ? 3 : 1); };
$('#addMore').onclick = () => { if (addToCart()) { show(1); flashCart(); } };
$('#back1').onclick = () => show(1);
$('#cartGo').onclick = () => show(3);
$('#back2').onclick = () => show(1);

// p3 요약: 편명·좌석·항목(빼기)·추가 요청. 좌석·메모를 입력하는 대로 바뀐다
function renderReview() {
  const t = k => L.t(k);
  const f = FLIGHT_ROW;
  const seat = $('#seat').value.trim().toUpperCase().replace(/\s/g, '');
  const note = $('#note').value.trim();
  $('#review').innerHTML =
    `<div>${esc(t('rFlight'))}: ${esc(f ? f.flight_no + ' (' + flightDateText(f) + ')' : '—')}</div>` +
    `<div>${esc(t('rSeat'))}: ${esc(seat || '—')}</div>` +
    `<div class="r-label">${esc(t('rItem'))}</div>` + cart.map(cartLineHtml).join('') +
    `<div>${esc(t('rNote'))}: ${esc(note || t('rNone'))}</div>`;
}
$('#seat').addEventListener('input', renderReview);
$('#note').addEventListener('input', renderReview);

$('#register').onclick = async () => {
  if (!cart.length) { show(1); return; }
  const seat = $('#seat').value.trim().toUpperCase().replace(/\s/g, '');
  if (!SEAT_RE.test(seat)) { alert(L.t('aSeat')); $('#seat').focus(); return; }
  $('#seat').value = seat;
  const items = cart.map(({ mealIdx: _, ...l }) => l);
  draft = { tail_no: TAIL, seat, note: $('#note').value.trim() || null, items, ...summarize(items) };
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
    $('#sentText').textContent = reqTitle(row);
    $('#sentBanner').classList.remove('hidden');
    clearTimeout(sentTimer);
    sentTimer = setTimeout(() => { $('#sentBanner').classList.add('hidden'); justSentId = null; renderMine(); }, 6000);
  } catch (err) {
    console.error(err);
    const off = String(err && err.message).match(/ITEM_UNAVAILABLE:(.+)$/);
    if (off) {
      // 그 사이 품절됨 → 안내하고 목록 새로 받기
      const name = off[1].trim(), mi = MEALS.findIndex(m => m[0] + ' · ' + m[2] === name);
      await loadOff();
      alert(L.t('aUnavailable', { x: mi >= 0 ? mealName(mi) : L.opt(name) }));
      show(1);
      return;
    }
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
  type = null; picks = {}; mealChoice = ''; mealIdx = -1; draft = null; cart = [];
  if (!SEAT_RE.test(qrSeat)) $('#seat').value = '';
  $('#note').value = '';
  renderCart();
}

// 요청 한 건을 한 줄로: 한 가지면 '편의용품 · 담요 ×2', 여러 가지면 '커피 ×2 · 담요 · 휴지'
function reqTitle(r) {
  const lines = Array.isArray(r.items) && r.items.length ? r.items : null;
  if (lines && lines.length > 1) return lines.map(l => L.opt(l.item) + qtyText(l.quantity)).join(' · ');
  const l = lines ? lines[0] : r;
  return `${L.svc(l.category)[0]} · ${L.opt(l.item)}${qtyText(l.quantity)}`;
}

// ---------- 내 요청 (실시간 상태) ----------
// 이 기기에서 보낸 요청 id — 운항편 + QR 좌석마다 따로 보관
// (같은 폰으로 다른 좌석의 QR이나 다음 비행에 들어가면 이전 요청이 보이지 않게)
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
  if (!confirm(L.t('cancelAsk', { x: reqTitle(r) }))) return;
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
      <div><b>${esc(reqTitle(r))}</b><br>
      <small>${esc(r.seat)} · ${timeText(r.created_at)}${r.handled_by ? ' · ' + L.t('by') + ' ' + esc(r.handled_by) : ''}</small></div>
      <div class="my-side">
        <span class="badge s-${r.status}">${L.status(r.status)}</span>
        ${r.status === 'pending' ? `<button type="button" class="link-btn" data-cancel="${esc(r.id)}">${esc(L.t('cancel'))}</button>` : ''}
      </div>
    </div>`;
}
// 종료됐다 다시 시작한 운항편이면 그 시작 이후의 요청만 (이전 승객 요청 숨김)
const afterStart = r => !(FLIGHT_ROW && FLIGHT_ROW.started_at) || new Date(r.created_at) >= new Date(FLIGHT_ROW.started_at);
function renderMine() {
  myRows = myRows.filter(afterStart);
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

// ---------- 눌림 반응 ----------
// CSS :active 로 눌린 모양을 보여 준다(iOS Safari는 touchstart 리스너가 있어야 :active가 동작)
document.addEventListener('touchstart', () => {}, { passive: true });
document.addEventListener('pointerdown', e => {
  if (e.target.closest('.tile, .option, .pick-row button, .meal-card, .primary') && navigator.vibrate) navigator.vibrate(8);
});

// ---------- 언어 ----------
function setText(sel, key, html) { const e = $(sel); if (e) e[html ? 'innerHTML' : 'textContent'] = L.t(key); }
function applyLang() {
  document.title = L.t('title');
  if (window.BoardingPass) window.BoardingPass.render();
  setText('.hero h1', 'h1', 1); setText('.hero p', 'hero', 1);
  setText('#sentTitle', 'sent'); setText('#sentBanner small', 'sentSub'); setText('#clearDone', 'clearDone');
  setText('#p1 h2', 's1h'); setText('#p1 .desc', 's1d'); setText('#retryFlight', 'retry');
  $('#p1 .alert:last-child').innerHTML = L.t('emergency');
  setText('.meal-title', 'mealTitle'); setText('.meal-panel > .desc', 'mealDesc'); setText('.meal-caption', 'mealCaption');
  setText('#lblAbout', 'sheetAbout'); setText('#lblIng', 'sheetIng'); setText('#lblAll', 'sheetAll');
  setText('.sheet-note', 'sheetNote'); setText('#mealInfoPick', 'sheetPick'); setText('#mealInfoClose', 'close');
  setText('.panel b', 'optLabel');
  setText('label[for=seat]', 'seatLabel'); $('#seat').placeholder = L.t('seatPh');
  setText('#seatHelp', seatFromQr ? 'seatHelpQr' : 'seatHelp');
  setText('label[for=note]', 'noteLabel'); $('#note').placeholder = L.t('notePh');
  setText('#noteWarn', 'noteWarn'); $('#noteWarn').classList.toggle('hidden', L.lang === 'ko');
  setText('#reviewBtn', 'review'); setText('#addMore', 'addMore'); setText('#back1', 'back1'); setText('#cartGo', 'cartGo');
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
  renderCart();
  if (curStep === 3) renderReview();
  if ($('#mealInfo').open) renderMealInfo();
  renderFlight(); renderMine();
  $('#langSel').value = L.lang;
  $('#langCur').textContent = (L.LANGS.find(l => l[0] === L.lang) || [, ''])[1];
  if (!$('#langHint').classList.contains('hidden')) renderLangHint();
}
// 목록: 그 나라 말 + 영어 이름 (한국어 — Korean)
const LANG_EN = { ko: 'Korean', ja: 'Japanese', zh: 'Chinese', fr: 'French', de: 'German', es: 'Spanish' };
$('#langSel').innerHTML = L.LANGS.map(l => `<option value="${l[0]}">${l[1]}${LANG_EN[l[0]] ? ' — ' + LANG_EN[l[0]] : ''}</option>`).join('');
$('#langSel').onchange = e => { L.set(e.target.value); hideLangHint(); applyLang(); };

// 처음 방문(언어를 고른 적 없음)에만: 버튼 아래 '여기를 눌러 언어를 바꿀 수 있어요' 말풍선
const LANG_HINT_KEY = 'cabin-care-lang-hint';
function renderLangHint() {
  $('#langHint').innerHTML = esc(L.t('langHint')) + (L.lang !== 'en' ? `<small>Tap here to change the language</small>` : '');
}
function hideLangHint() {
  $('#langHint').classList.add('hidden');
  try { localStorage.setItem(LANG_HINT_KEY, '1'); } catch {}
}
(() => {
  let seen = true;
  try { seen = !!(localStorage.getItem('cabin-care-lang') || localStorage.getItem(LANG_HINT_KEY)); } catch {}
  if (seen) return;
  renderLangHint();
  $('#langHint').classList.remove('hidden');
  setTimeout(hideLangHint, 8000);
  document.addEventListener('pointerdown', hideLangHint, { once: true });
})();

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
  if (window.BoardingPass) window.BoardingPass.refresh(); // (시연 브랜치) 탑승권의 운항 상태·요청 버튼
  if (!changed) return;
  // 운항편이 바뀌면 내 요청 목록·실시간 구독도 그 운항편으로
  if (unsubRequests) { unsubRequests(); unsubRequests = null; }
  MY_KEY = 'cabin-care-my-ids:' + (f ? f.id : 'none') + ':' + (seatFromQr ? qrSeat : '-');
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
