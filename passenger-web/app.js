// CABIN CARE · 고객(승객) 화면
const $ = s => document.querySelector(s);
const API = window.CabinAPI;
const esc = API.esc;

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
if (SEAT_RE.test(qrSeat)) {
  $('#seat').value = qrSeat;
  $('#seatHelp').textContent = 'QR 코드로 좌석이 자동 입력되었습니다. 다르면 수정해 주세요.';
}
let FLIGHT_ROW = null; // 지금 운항 중인 운항편 {id: 'KE901-20261112', flight_no, flight_date, tail_no, status}
let flightChecked = false; // 서버에 한 번 확인했는지

function flightDateText(f) {
  const [, m, d] = (f.flight_date || '').split('-').map(Number);
  return m ? `${m}월 ${d}일` : '';
}
function renderFlight() {
  const chip = $('#seatChip');
  const seat = SEAT_RE.test(qrSeat) ? ' · 좌석 ' + qrSeat : '';
  chip.textContent = FLIGHT_ROW ? `✈ ${FLIGHT_ROW.flight_no} · ${flightDateText(FLIGHT_ROW)}${seat}`
    : flightChecked ? `✈${seat ? seat.replace(' · ', ' ') : ' 좌석 미지정'}` : `✈ 운항 정보 확인 중${seat}`;
  chip.classList.remove('hidden');
  const off = !FLIGHT_ROW;
  $('#tiles').classList.toggle('off', off);
  $('#noFlight').classList.toggle('hidden', !off || !flightChecked);
  $('#noFlightText').textContent = !TAIL
    ? '좌석의 QR 코드를 다시 스캔해 주세요.'
    : '현재 운항 중인 항공편이 없습니다. 승무원이 비행을 시작하면 바로 요청하실 수 있습니다.';
}

$('#modeTag').textContent = API.mode === 'server' ? '● 실시간 서버 연결됨' : '● 로컬 시연 모드 (서버 미설정)';
if (API.mode !== 'server') $('#sendNote').textContent = '서버가 설정되지 않아 이 브라우저 안에서만 공유되는 시연 모드입니다.';

// ---------- 상태 ----------
let type = null, opt = '', qty = 1, mealChoice = '', draft = null, justSentId = null, sentTimer = null;

$('#tiles').innerHTML = SERVICES.map(d =>
  `<button class="tile" data-type="${d[0]}"><span class="emoji">${d[1]}</span><b>${d[2]}</b><small>${d[3]}</small></button>`).join('');
// 메뉴 카드: 위(사진·이름)를 누르면 선택, 아래 '재료 보기'를 누르면 재료·알레르기 정보
$('#mealGrid').innerHTML = MEALS.map((m, i) =>
  `<div class="meal-item" data-item="${i}"><button type="button" class="meal-card" data-meal="${i}" aria-pressed="false"><img src="img/meal-${i}.webp" alt="${m[2]} 기내식 사진"><span class="meal-meta"><span class="meal-tag">${m[0]} · ${m[1]}</span><strong>${m[2]}</strong></span><span class="meal-check">선택</span></button><button type="button" class="meal-info-btn" data-info="${i}">ⓘ 재료 보기</button></div>`).join('');

const STEP_NAMES = ['서비스 선택', '요청 작성', '내용 확인'];
function show(n) {
  for (let i = 1; i <= 3; i++) $('#p' + i).classList.toggle('hidden', i !== n);
  // 진행 표시 (누를 수 없는 막대)
  $('#stepName').textContent = STEP_NAMES[n - 1];
  $('#stepCount').textContent = `${n} / 3 단계`;
  $('#stepFill').style.width = (n / 3 * 100) + '%';
  if (n !== 1) $('#sentBanner').classList.add('hidden');
  $('#myBox').classList.toggle('hidden', n !== 1 || !myRows.length);
  window.scrollTo(0, 0);
}

$('#tiles').onclick = e => {
  const b = e.target.closest('[data-type]'); if (!b || !FLIGHT_ROW) return;
  type = SERVICES.find(d => d[0] === b.dataset.type);
  opt = ''; mealChoice = ''; qty = 1;
  selectMeal(-1);
  $('#mealPanel').classList.toggle('hidden', type[0] !== 'meal');
  $('#quantity').textContent = qty;
  $('#qtyBox').classList.toggle('hidden', !HAS_QTY.includes(type[0]));
  $('#heading').textContent = type[2];
  $('#options').innerHTML = type[4].map(x => `<button type="button" class="option" data-option="${x}">${x}</button>`).join('');
  show(2);
};
function selectMeal(i) {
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
  const m = MEALS[i];
  infoIndex = i;
  $('#mealInfoImg').src = `img/meal-${i}.webp`;
  $('#mealInfoImg').alt = `${m[2]} 기내식 사진`;
  $('#mealInfoTag').textContent = `${m[0]} · ${m[1]}`;
  $('#mealInfoName').textContent = m[2];
  $('#mealInfoIngredients').innerHTML = m[3].map(x => `<span class="chip">${esc(x)}</span>`).join('');
  $('#mealInfoAllergens').innerHTML = m[4].map(x => `<span class="chip warn">${esc(x)}</span>`).join('');
  $('#mealInfo').showModal();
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
  return `편명: ${f.flight_no}${FLIGHT_ROW ? ' (' + flightDateText(FLIGHT_ROW) + ')' : ''}\n좌석 번호: ${r.seat}\n서비스: ${r.category_label}\n요청 항목: ${r.item}` +
    (r.meal ? `\n선택 메뉴: ${r.meal}` : '') + (HAS_QTY.includes(r.category) ? `\n수량: ${r.quantity}` : '') +
    `\n추가 요청: ${r.note || '없음'}`;
}

$('#reviewBtn').onclick = () => {
  const seat = $('#seat').value.trim().toUpperCase().replace(/\s/g, '');
  if (!opt) { alert('요청 항목을 선택해 주세요.'); return; }
  if (type[0] === 'meal' && !mealChoice) { alert('문의할 기내식 메뉴를 사진에서 선택해 주세요.'); $('#mealPanel').scrollIntoView({ behavior: 'smooth' }); return; }
  if (!SEAT_RE.test(seat)) { alert('좌석 번호를 확인해 주세요. 예: 24A'); $('#seat').focus(); return; }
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
  btn.disabled = true; btn.textContent = '보내는 중…';
  try {
    const row = await API.create(draft);
    saveMyId(row.id);
    upsertMine(row);
    resetForm();
    // 처음 화면으로 돌아가 '전달됨' 안내 + 내 요청 목록(실시간 상태)을 함께 보여준다
    justSentId = row.id;
    show(1);
    renderMine();
    $('#sentText').textContent = `${row.category_label} · ${row.item}${row.quantity > 1 ? ' ×' + row.quantity : ''}`;
    $('#sentBanner').classList.remove('hidden');
    clearTimeout(sentTimer);
    sentTimer = setTimeout(() => { $('#sentBanner').classList.add('hidden'); justSentId = null; renderMine(); }, 6000);
  } catch (err) {
    console.error(err);
    if (String(err && err.message).includes('NO_ACTIVE_FLIGHT')) {
      // 그 사이 비행이 종료됨
      await loadFlight();
      alert('운항 중인 항공편이 없어 요청을 보낼 수 없습니다.\n급한 요청은 승무원 호출 버튼을 이용해 주세요.');
      show(1);
    } else {
      alert('요청을 보내지 못했습니다. 네트워크를 확인하고 다시 시도해 주세요.\n급한 요청은 승무원 호출 버튼을 이용해 주세요.');
    }
  } finally {
    btn.disabled = false; btn.textContent = '요청 보내기 →';
  }
};
function resetForm() {
  type = null; opt = ''; qty = 1; mealChoice = ''; draft = null;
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
  if (!confirm(`${r.category_label} · ${r.item} 요청을 취소할까요?`)) return;
  let done = false;
  try { done = await API.cancel(id); } catch (e) {
    console.error(e);
    alert('요청을 취소하지 못했습니다. 네트워크를 확인하고 다시 시도해 주세요.');
    return;
  }
  if (!done) {
    // 그 사이 승무원이 확인함 → 최신 상태로 갱신
    try { (await API.getMany([id])).forEach(upsertMine); } catch {}
    renderMine();
    alert('승무원이 이미 요청을 확인해 취소할 수 없습니다.\n변경이 필요하면 승무원 호출 버튼을 이용해 주세요.');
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

function myItem(r) {
  return `
    <div class="my-item${r.id === justSentId ? ' just' : ''}">
      <div><b>${esc(r.category_label)} · ${esc(r.item)}</b>${r.quantity > 1 ? ' ×' + r.quantity : ''}<br>
      <small>${esc(r.seat)} · ${API.timeText(r.created_at)}${r.handled_by ? ' · 담당 ' + esc(r.handled_by) : ''}</small></div>
      <div class="my-side">
        <span class="badge s-${r.status}">${API.STATUS_LABEL[r.status]}</span>
        ${r.status === 'pending' ? `<button type="button" class="link-btn" data-cancel="${esc(r.id)}">취소</button>` : ''}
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
  t.textContent = myOpen ? '접기 ▴' : `이전 요청 ${rest.length}개 더 보기 ▾`;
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
  renderFlight();
  await loadFlight();
  // 승무원이 비행을 시작·종료하면 바로 반영
  if (TAIL) API.watchFlight(TAIL, loadFlight);
})();
