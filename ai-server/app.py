"""CABIN CARE AI API 서버 (v3.3, docs/DESIGN_V33.md)

POST /v1/assist   {message, lang?, booking_id?, history?}  + Authorization: Bearer <Supabase 로그인 토큰>
  history(v4.12): 최근 대화 8개까지 [{role: user|assistant, text, items?, needs_crew?}] — 저장하지 않음
  → {reply, items[], needs_crew, timing}
GET  /health      → {ok, model, ollama}

- 로그인한 회원만: 토큰을 Supabase /auth/v1/user 로 확인(공개 키만 사용, secret 키 없음)
- 항공편 정보는 앱이 보낸 값이 아니라, 회원 본인 토큰으로 예약을 조회해 넣는다(RLS로 본인 것만)
- 메시지 500자, 회원당 1분 10회 제한
- AI 출력은 assistant.validate 로 서비스 목록과 대조
- 품절·제공 중단(catalog_status, 누구나 읽기)을 30초마다 받아 AI에게 알리고 출력에서도 뺀다 (v4.4)
"""
import json
import os
import threading
import time
import urllib.error
import urllib.request
from typing import Any, Dict, List, Optional

from fastapi import FastAPI, Header, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

import assistant

SUPABASE_URL = os.environ.get("SUPABASE_URL", "").rstrip("/")
SUPABASE_KEY = os.environ.get("SUPABASE_KEY", "")  # 공개(publishable) 키
MODEL = os.environ.get("MODEL", "qwen2.5:7b")
RATE_PER_MIN = int(os.environ.get("RATE_PER_MIN", "10"))

app = FastAPI(title="CABIN CARE AI", docs_url=None, redoc_url=None)
# 토큰이 있어야 쓸 수 있으므로 출처는 열어 둔다(웹 빌드로 시험할 때 필요)
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["GET", "POST"], allow_headers=["Authorization", "Content-Type"])


class AssistIn(BaseModel):
    message: str = Field(..., min_length=1, max_length=500)
    lang: str = Field("ko", max_length=5)
    booking_id: Optional[str] = Field(None, max_length=64)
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


# ---------- 회원당 횟수 제한 ----------
_hits = {}
_hits_lock = threading.Lock()


def rate_limit(uid):
    now = time.time()
    with _hits_lock:
        recent = [t for t in _hits.get(uid, []) if now - t < 60]
        if len(recent) >= RATE_PER_MIN:
            raise HTTPException(429, "TOO_MANY")
        recent.append(now)
        _hits[uid] = recent


# ---------- 내 티켓의 항공편 (본인 토큰으로 조회 → 남의 예약은 RLS로 안 보임) ----------
def flight_of(booking_id, token):
    if not booking_id:
        return None
    try:
        rows = _supabase_get(
            "/rest/v1/bookings?select=seat,flight:flights(flight_no,origin,destination,dep_time,arr_time)&id=eq."
            + urllib.request.quote(booking_id), token)
    except Exception:
        return None
    if not rows or not rows[0].get("flight"):
        return None
    f = rows[0]["flight"]

    def hhmm(iso):
        # 'YYYY-MM-DDTHH:MM:SS+00:00' → 한국 시간(UTC+9) HH:MM (시연 노선은 모두 UTC+9)
        if not iso:
            return "--:--"
        h, m = int(iso[11:13]), int(iso[14:16])
        off = iso[19:] if len(iso) > 19 else "+00:00"
        if off.startswith("+00") or off == "Z":
            h = (h + 9) % 24
        return "{:02d}:{:02d}".format(h, m)

    return {"flight_no": f["flight_no"], "origin": f.get("origin") or "", "destination": f.get("destination") or "",
            "dep": hhmm(f.get("dep_time")), "arr": hhmm(f.get("arr_time")), "seat": rows[0]["seat"]}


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


# ---------- 엔드포인트 ----------
@app.get("/health")
def health():
    try:
        with urllib.request.urlopen(assistant.OLLAMA + "/api/tags", timeout=3) as r:
            names = [m["name"] for m in json.load(r).get("models", [])]
        ollama = MODEL in names
    except Exception:
        ollama = False
    return {"ok": ollama, "model": MODEL, "ollama": ollama}


@app.post("/v1/assist")
def assist(body: AssistIn, authorization: Optional[str] = Header(None)):
    uid, token = user_of(authorization)
    rate_limit(uid)
    flight = flight_of(body.booking_id, token)
    try:
        out = assistant.ask(body.message.strip(), MODEL, flight, body.lang, off=unavailable(), history=body.history)
    except Exception:
        raise HTTPException(503, "AI_UNAVAILABLE")
    out.pop("dropped", None)
    return out


@app.on_event("startup")
def warm_up():
    # 모델을 미리 메모리에 올려 첫 요청이 느리지 않게 (실패해도 서버는 뜬다)
    def go():
        try:
            assistant.ask("안녕하세요", MODEL)
        except Exception:
            pass
    threading.Thread(target=go, daemon=True).start()
