"""CABIN CARE AI API 서버 (v3.3, docs/DESIGN_V33.md)

POST /v1/assist   두 가지 길
  ① 회원(고객 앱): {message, lang?, booking_id?, history?}  + Authorization: Bearer <Supabase 로그인 토큰>
  ② 좌석 QR(v4.13, 승객 웹·QR 웹): {message, lang?, tail_no, seat, history?}  — 로그인 없음
  history(v4.12): 최근 대화 8개까지 [{role: user|assistant, text, items?, needs_crew?}] — 저장하지 않음
  → {reply, items[], needs_crew, timing}
GET  /health      → {ok, model, ollama, supabase}
GET  /admin/usage  (v4.14) 운영 관리자만 — 외부 API 사용량·상한·최근 호출 (docs/UI_SPEC.md 6.15)
POST /admin/limits (v4.14) 운영 관리자만 — {api, limit} 하루 상한 바꾸기(배포 없이 바로)
  관리자 확인: 운영 페이지 로그인 토큰을 ADMIN_SUPABASE(포트폴리오 프로젝트, 두 서버 모두)의 /auth/v1/user + is_admin()으로

- 회원: 토큰을 Supabase /auth/v1/user 로 확인(공개 키만 사용, secret 키 없음).
  항공편 정보는 앱이 보낸 값이 아니라, 회원 본인 토큰으로 예약을 조회해 넣는다(RLS로 본인 것만)
- 좌석 QR: 그 기체가 지금 '운항 중'(active)일 때만 받는다(QR로 보내는 요청과 같은 규칙). 좌석은 DB의 valid_seat로 확인.
  횟수 제한은 좌석당 1분 10회 + 접속 주소(IP)당 1분 20회 + 기체당 1분 60회
- 시각은 공항 현지 시각(DB airports.tz), 기종(aircraft.model)·비행 시간도 지시문에 (v4.13)
- 메시지 500자, 회원당 1분 10회 제한
- AI 출력은 assistant.validate 로 서비스 목록과 대조
- 품절·제공 중단(catalog_status, 누구나 읽기)을 30초마다 받아 AI에게 알리고 출력에서도 뺀다 (v4.4)
"""
import json
import os
import queue
import re
import threading
import time
import urllib.error
import urllib.request
from typing import Any, Dict, List, Optional

from fastapi import FastAPI, Header, HTTPException, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import StreamingResponse
from pydantic import BaseModel, Field

import assistant
import general
import usage

SUPABASE_URL = os.environ.get("SUPABASE_URL", "").rstrip("/")
SUPABASE_KEY = os.environ.get("SUPABASE_KEY", "")  # 공개(publishable) 키
MODEL = os.environ.get("MODEL", "qwen2.5:7b")
RATE_PER_MIN = int(os.environ.get("RATE_PER_MIN", "10"))          # 회원당·좌석당
QR_IP_PER_MIN = int(os.environ.get("QR_IP_PER_MIN", "20"))        # 좌석 QR: 접속 주소당
QR_TAIL_PER_MIN = int(os.environ.get("QR_TAIL_PER_MIN", "60"))    # 좌석 QR: 기체당 (젯슨 하나를 지키는 마지막 줄)
# 시험 화면 (v4.13, dev.sh만 켬): GET /playground, /playground/prompt, 답에 dropped·flight를 함께. 젯슨 배포에서는 꺼짐
PLAYGROUND = os.environ.get("PLAYGROUND") == "1"
# 두 트랙 (v4.14, docs/DESIGN_AI_TRACKS.md): 분류 → 서비스(트랙 1) / 일반 대화(트랙 2). 시연용 컨테이너·dev.sh만 켬
GENERAL = os.environ.get("GENERAL") == "1"
# 시험 화면의 'DB 없이' 모드 (PLAYGROUND일 때만 받음): Supabase를 부르지 않는 가상 항공편
MOCK_FLIGHT = {"flight_no": "KE901", "origin": "ICN", "destination": "CDG", "dep": "12:05", "arr": "18:35",
               "seat": "30C", "model": "B777-300ER", "duration": "14 h 30 min"}

# 운영 페이지(관리자 로그인)가 쓰는 Supabase — 시연용 서버도 관리자 확인은 이쪽으로 (v4.14)
ADMIN_SUPABASE_URL = os.environ.get("ADMIN_SUPABASE_URL", SUPABASE_URL).rstrip("/")
ADMIN_SUPABASE_KEY = os.environ.get("ADMIN_SUPABASE_KEY", SUPABASE_KEY)

app = FastAPI(title="CABIN CARE AI", docs_url=None, redoc_url=None)
# 회원 토큰이나 운항 중인 기체·좌석이 있어야 쓸 수 있으므로 출처는 열어 둔다(웹 빌드·QR 웹에서 부름)
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["GET", "POST"], allow_headers=["Authorization", "Content-Type"])


class AssistIn(BaseModel):
    message: str = Field(..., min_length=1, max_length=500)
    lang: str = Field("ko", max_length=5)
    booking_id: Optional[str] = Field(None, max_length=64)
    # 좌석 QR (v4.13) — 로그인 없이 기체 번호 + 좌석
    tail_no: Optional[str] = Field(None, max_length=12)
    seat: Optional[str] = Field(None, max_length=5)
    mock: bool = False  # 시험 화면 'DB 없이' (PLAYGROUND일 때만 의미 있음)
    # 앞 대화 (v4.12) — 모양·크기는 assistant.clean_history가 다시 검사
    history: List[Dict[str, Any]] = Field(default_factory=list, max_length=20)


# ---------- 회원 확인 (토큰 → 사용자, 5분 캐시) ----------
_users = {}
_users_lock = threading.Lock()


def _supabase_get(path, token):
    req = urllib.request.Request(SUPABASE_URL + path, headers={"apikey": SUPABASE_KEY, "Authorization": "Bearer " + token})
    with urllib.request.urlopen(req, timeout=10) as r:
        return json.load(r)


def user_of(authorization):
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(401, "LOGIN_REQUIRED")
    token = authorization[7:].strip()
    now = time.time()
    with _users_lock:
        hit = _users.get(token)
        if hit and hit[1] > now:
            return hit[0], token
    try:
        user = _supabase_get("/auth/v1/user", token)
    except urllib.error.HTTPError:
        raise HTTPException(401, "LOGIN_REQUIRED")
    except Exception:
        raise HTTPException(503, "AUTH_UNAVAILABLE")
    uid = user.get("id")
    if not uid:
        raise HTTPException(401, "LOGIN_REQUIRED")
    with _users_lock:
        if len(_users) > 2000:
            _users.clear()
        _users[token] = (uid, now + 300)
    return uid, token


# ---------- 횟수 제한 (1분 창) ----------
_hits = {}
_hits_lock = threading.Lock()


def rate_limit(*limits):
    """limits: (열쇠, 1분 최대) 여러 개 — 하나라도 넘으면 429, 모두 통과해야 한 번으로 센다"""
    now = time.time()
    with _hits_lock:
        if len(_hits) > 5000:  # 오래된 열쇠 정리 (접속 주소가 많아져도 메모리가 늘지 않게)
            for k in [k for k, v in _hits.items() if not v or now - v[-1] >= 60]:
                del _hits[k]
        recents = []
        for key, limit in limits:
            recent = [t for t in _hits.get(key, []) if now - t < 60]
            if len(recent) >= limit:
                raise HTTPException(429, "TOO_MANY")
            recents.append((key, recent))
        for key, recent in recents:
            recent.append(now)
            _hits[key] = recent


def client_ip(request):
    """접속 주소. Tailscale Funnel은 젯슨 안(127.0.0.1)에서 넘겨주므로 그때만 X-Forwarded-For의 마지막 값
    (승객이 직접 넣은 값은 앞에 붙고, Funnel이 본 주소가 마지막에 붙는다)"""
    peer = request.client.host if request.client else ""
    if peer in ("127.0.0.1", "::1"):
        parts = [p.strip() for p in request.headers.get("x-forwarded-for", "").split(",") if p.strip()]
        if parts:
            return parts[-1]
    return peer


# ---------- 공항 시간대 (DB airports.tz, 누구나 읽기, 10분 캐시) ----------
_tz = {"at": 0.0, "value": {}}
_tz_lock = threading.Lock()


def airport_tz():
    now = time.time()
    with _tz_lock:
        if now - _tz["at"] < 600:
            return _tz["value"]
    try:
        value = {r["code"]: r["tz"] for r in _supabase_get("/rest/v1/airports?select=code,tz", SUPABASE_KEY)}
    except Exception:
        with _tz_lock:
            return _tz["value"]  # 못 받으면 마지막 값 (비었으면 assistant.AIRPORT_TZ)
    with _tz_lock:
        _tz["at"], _tz["value"] = now, value
    return value


FLIGHT_COLS = "flight_no,origin,destination,dep_time,arr_time,aircraft(model)"


# ---------- 내 티켓의 항공편 (본인 토큰으로 조회 → 남의 예약은 RLS로 안 보임) ----------
def flight_of(booking_id, token):
    if not booking_id:
        return None
    try:
        rows = _supabase_get(
            "/rest/v1/bookings?select=seat,flight:flights(" + FLIGHT_COLS + ")&id=eq."
            + urllib.request.quote(booking_id), token)
    except Exception:
        return None
    if not rows or not rows[0].get("flight"):
        return None
    return assistant.flight_info(rows[0]["flight"], rows[0]["seat"], airport_tz())


# ---------- 좌석 QR: 운항 중인 편 · 좌석 확인 (v4.13) ----------
TAIL_RE = re.compile(r"^[A-Z0-9-]{2,10}$")
SEAT_RE = re.compile(r"^[1-9][0-9]{0,2}[A-Z]$")
_seat_ok = {}            # 좌석 → 좌석 규칙(valid_seat) 결과 (좌석 배치는 잘 안 바뀜, 서버를 다시 켜면 비움)
_active = {}             # 기체 → (운항 중인 편 행 또는 None, 만료 시각) — 15초
_qr_lock = threading.Lock()


def qr_seat(tail_no, seat):
    """주소 모양만 먼저 본다 (DB를 부르기 전, 횟수 제한 전에)"""
    tail = (tail_no or "").strip().upper()
    seat = (seat or "").strip().upper()
    if not TAIL_RE.match(tail) or not SEAT_RE.match(seat):
        raise HTTPException(400, "BAD_SEAT")
    return tail, seat


def qr_flight(tail, seat):
    """그 기체의 운항 중인 편 + 좌석 → 지시문용 항공편 정보. 운항 중이 아니면 403 NOT_FLYING"""
    now = time.time()
    with _qr_lock:
        ok = _seat_ok.get(seat)
        hit = _active.get(tail)
    try:
        if ok is None:
            req = urllib.request.Request(SUPABASE_URL + "/rest/v1/rpc/valid_seat", data=json.dumps({"s": seat}).encode(),
                                         headers={"apikey": SUPABASE_KEY, "Authorization": "Bearer " + SUPABASE_KEY,
                                                  "Content-Type": "application/json"})
            with urllib.request.urlopen(req, timeout=10) as r:
                ok = json.load(r) is True
            with _qr_lock:
                if len(_seat_ok) > 2000:
                    _seat_ok.clear()
                _seat_ok[seat] = ok
        if not ok:
            raise HTTPException(400, "BAD_SEAT")
        if not hit or hit[1] <= now:
            rows = _supabase_get("/rest/v1/flights?select=" + FLIGHT_COLS + "&status=eq.active&tail_no=eq."
                                 + urllib.request.quote(tail) + "&limit=1", SUPABASE_KEY)
            hit = (rows[0] if rows else None, now + 15)
            with _qr_lock:
                if len(_active) > 500:
                    _active.clear()
                _active[tail] = hit
    except HTTPException:
        raise
    except Exception:
        raise HTTPException(503, "DB_UNAVAILABLE")
    if not hit[0]:
        raise HTTPException(403, "NOT_FLYING")
    return assistant.flight_info(hit[0], seat, airport_tz())


# ---------- 품절·제공 중단 (운영 페이지 catalog_status, 공개 읽기, 30초 캐시) ----------
_off = {"at": 0.0, "value": {"items": set(), "meals": set()}}
_off_lock = threading.Lock()


def unavailable():
    now = time.time()
    with _off_lock:
        if now - _off["at"] < 30:
            return _off["value"]
    try:
        rows = _supabase_get("/rest/v1/catalog_status?select=kind,category,name", SUPABASE_KEY)
        value = {"items": {(r["category"], r["name"]) for r in rows if r["kind"] == "item"},
                 "meals": {r["name"] for r in rows if r["kind"] == "meal"}}
    except Exception:
        with _off_lock:
            return _off["value"]  # 못 받으면 마지막 값 (앱이 보낼 때 서버 트리거가 다시 막음)
    with _off_lock:
        _off["at"], _off["value"] = now, value
    return value


# ---------- 운영 관리자 확인 (v4.14, AI 사용량) ----------
_admins = {}


def _admin_call(path, token, body=None):
    req = urllib.request.Request(ADMIN_SUPABASE_URL + path, data=None if body is None else json.dumps(body).encode(),
                                 headers={"apikey": ADMIN_SUPABASE_KEY, "Authorization": "Bearer " + token, "Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=10) as r:
        return json.load(r)


def admin_of(authorization):
    """운영 페이지 로그인 토큰 → 관리자 이메일(기록용). 로그인이 아니면 401, 관리자가 아니면 403 (1분 캐시)"""
    if not ADMIN_SUPABASE_URL or not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(401, "LOGIN_REQUIRED")
    token = authorization[7:].strip()
    now = time.time()
    with _users_lock:
        hit = _admins.get(token)
        if hit and hit[1] > now:
            if hit[0] is None:
                raise HTTPException(403, "ADMIN_ONLY")
            return hit[0]
    try:
        user = _admin_call("/auth/v1/user", token)
        ok = _admin_call("/rest/v1/rpc/is_admin", token, {}) is True
    except urllib.error.HTTPError:
        raise HTTPException(401, "LOGIN_REQUIRED")
    except Exception:
        raise HTTPException(503, "AUTH_UNAVAILABLE")
    who = (user.get("email") or user.get("id") or "?") if ok else None
    with _users_lock:
        if len(_admins) > 200:
            _admins.clear()
        _admins[token] = (who, now + 60)
    if who is None:
        raise HTTPException(403, "ADMIN_ONLY")
    return who


class LimitIn(BaseModel):
    api: str = Field(..., max_length=20)
    limit: int


@app.get("/admin/usage")
def admin_usage(authorization: Optional[str] = Header(None)):
    admin_of(authorization)
    return usage.summary()


@app.post("/admin/limits")
def admin_limits(body: LimitIn, authorization: Optional[str] = Header(None)):
    who = admin_of(authorization)
    try:
        old, new = usage.set_limit(body.api, body.limit, who)
    except ValueError as e:
        raise HTTPException(400, str(e))
    return {"api": body.api, "old": old, "new": new}


# ---------- 엔드포인트 ----------
@app.get("/health")
def health():
    try:
        with urllib.request.urlopen(assistant.OLLAMA + "/api/tags", timeout=3) as r:
            names = [m["name"] for m in json.load(r).get("models", [])]
        ollama = MODEL in names
    except Exception:
        ollama = False
    # 어느 Supabase를 보는지 (시연용 프로젝트로 배포했는지 확인할 때) — 프로젝트 주소의 앞 이름만
    ref = SUPABASE_URL.split("//")[-1].split(".")[0] if SUPABASE_URL else None
    return {"ok": ollama, "model": MODEL, "ollama": ollama, "supabase": ref}


def _check(body, request, authorization):
    """누가 무엇으로 묻는지 확인하고 횟수 제한 → (항공편 정보, 품절). 실패는 HTTP 오류 (스트리밍 전에)"""
    if PLAYGROUND and body.mock:
        flight = dict(MOCK_FLIGHT, seat=(body.seat or "30C").strip().upper()[:4])
        return flight, {"items": set(), "meals": set()}
    if authorization or not (body.tail_no or body.seat):
        # ① 회원 (고객 앱) — 토큰이 없고 좌석 QR 값도 없으면 401
        uid, token = user_of(authorization)
        rate_limit(("user:" + uid, RATE_PER_MIN))
        flight = flight_of(body.booking_id, token)
    else:
        # ② 좌석 QR — 모양 확인 → 접속 주소 제한 → 운항 중·좌석 확인 → 좌석·기체 제한
        tail, seat = qr_seat(body.tail_no, body.seat)
        rate_limit(("ip:" + client_ip(request), QR_IP_PER_MIN))
        flight = qr_flight(tail, seat)
        rate_limit(("seat:" + tail + ":" + seat, RATE_PER_MIN), ("tail:" + tail, QR_TAIL_PER_MIN))
    return flight, unavailable()


def _answer(body, flight, off, on_event=None):
    """분류 → 트랙 1(assistant.ask) 또는 트랙 2(general.answer). GENERAL이 꺼져 있으면 v4.13과 같다"""
    msg = body.message.strip()
    stop = general.blocked(msg, body.lang) if GENERAL else None
    if stop:  # 지시 바꾸기·빼내기·해킹 시도 — 모델에 보내지 않음
        if on_event:
            on_event({"type": "start", "track": "general"})
        return stop
    if GENERAL:  # '파리 공항' 되묻기 뒤의 '샤를드골 공항'·'2번' → 앞 질문을 그 공항으로 (v4.14)
        msg = general.resolve_airport_choice(msg, body.history) or msg
    track = general.route(msg, MODEL, body.history) if GENERAL else "service"
    if on_event:
        on_event({"type": "start", "track": track})
    if track == "general":
        out = general.answer(msg, MODEL, flight, body.lang, history=body.history, on_event=on_event)
    else:
        out = assistant.ask(msg, MODEL, flight, body.lang, off=off, history=body.history)
        if GENERAL:
            out["track"] = "service"
    if PLAYGROUND:
        out["flight"] = flight  # 시험 화면: 모델이 본 항공편 정보 (dropped = 목록과 안 맞아 버린 항목)
    else:
        out.pop("dropped", None)
    return out


@app.post("/v1/assist")
def assist(body: AssistIn, request: Request, authorization: Optional[str] = Header(None)):
    flight, off = _check(body, request, authorization)
    try:
        return _answer(body, flight, off)
    except Exception:
        raise HTTPException(503, "AI_UNAVAILABLE")


@app.post("/v1/assist/stream")
def assist_stream(body: AssistIn, request: Request, authorization: Optional[str] = Header(None)):
    """같은 입력, NDJSON 한 줄씩: start → tool → delta(트랙 2만) → done(result) | error (v4.14)"""
    flight, off = _check(body, request, authorization)
    events = queue.Queue()

    def work():
        try:
            events.put({"type": "done", "result": _answer(body, flight, off, on_event=events.put)})
        except Exception:
            events.put({"type": "error", "code": "AI_UNAVAILABLE"})
        events.put(None)

    threading.Thread(target=work, daemon=True).start()

    def gen():
        while True:
            e = events.get()
            if e is None:
                return
            yield json.dumps(e, ensure_ascii=False) + "\n"

    return StreamingResponse(gen(), media_type="application/x-ndjson", headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"})


# ---------- 시험 화면 (dev.sh로 Mac에서 띄울 때만) ----------
if PLAYGROUND:
    from fastapi.responses import FileResponse, PlainTextResponse

    @app.get("/playground")
    def playground():
        return FileResponse(os.path.join(os.path.dirname(os.path.abspath(__file__)), "playground.html"))

    @app.get("/playground/prompt", response_class=PlainTextResponse)
    def playground_prompt(tail_no: str = "", seat: str = "", conversation: bool = False, mock: bool = False, track: str = "service"):
        # 모델이 받는 지시문 그대로 (좌석 QR 기준 항공편 포함) — track=general이면 트랙 2, route면 분류 지시문
        flight = None
        if mock:
            flight = dict(MOCK_FLIGHT, seat=(seat or "30C").upper()[:4])
        elif tail_no or seat:
            tail, s = qr_seat(tail_no, seat)
            flight = qr_flight(tail, s)
        if track == "general":
            return general.general_prompt(flight, "Korean")
        if track == "route":
            return general.ROUTE_PROMPT
        return assistant.system_prompt(flight, conversation)

    @app.get("/playground/config")
    def playground_config():
        return {"general": GENERAL, "catalog": assistant.CATALOG_FILE, "supabase": SUPABASE_URL.split("//")[-1].split(".")[0] if SUPABASE_URL else None}


@app.on_event("startup")
def warm_up():
    # 모델을 미리 메모리에 올려 첫 요청이 느리지 않게 (실패해도 서버는 뜬다)
    def go():
        try:
            assistant.ask("안녕하세요", MODEL)
        except Exception:
            pass
    threading.Thread(target=go, daemon=True).start()
