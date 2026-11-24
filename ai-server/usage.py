"""외부 API 사용 기록·하루 상한 (v4.14, docs/UI_SPEC.md 6.15 'AI 사용량')

- 외부 API를 실제로 부를 때마다 한 줄: 시각·API·결과(ok/error/limit)·걸린 ms. 질문 내용·승객 정보는 남기지 않는다
- 하루 상한은 한국 시간 하루 기준으로 ok+error 횟수를 센다. 상한 값은 DB에 두어 운영 페이지에서 배포 없이 바꾼다
- 저장: SQLite (USAGE_DB, 젯슨에서는 컨테이너 밖 ~/cabin-ai/data/<이름>/usage.db 를 /data 로 붙임).
  폴더가 없으면(내 컴퓨터 dev.sh·테스트) 메모리에만 — 껐다 켜면 사라짐
- 90일 지난 기록은 지운다
"""
import datetime
import os
import sqlite3
import threading
import time

KST = datetime.timezone(datetime.timedelta(hours=9))
KEEP_DAYS = 90
LIMIT_MIN, LIMIT_MAX = 0, 10000

# 순서 = 운영 페이지 표 순서. limit None = 상한 없음(무료·키 없음). free_month = 무료 월 사용량(참고)
APIS = [
    {"id": "google", "limit": int(os.environ.get("GOOGLE_DAILY_MAX", "30")), "free_month": 1000},        # 평점 포함 장소 추천·주변 (Enterprise)
    {"id": "google_find", "limit": int(os.environ.get("GOOGLE_FIND_MAX", "100")), "free_month": 5000},   # 길찾기 장소 번호 (Text Search Pro)
    {"id": "google_route", "limit": int(os.environ.get("GOOGLE_ROUTE_MAX", "100")), "free_month": 5000}, # 대중교통 경로 (Routes API)
    {"id": "kakao", "limit": int(os.environ.get("KAKAO_DAILY_MAX", "2000")), "free_month": 3000000},     # 카카오 로컬
    {"id": "weather", "limit": None, "free_month": None},    # Open-Meteo 예보
    {"id": "geocode", "limit": None, "free_month": None},    # Open-Meteo 지오코딩
    {"id": "news", "limit": None, "free_month": None},       # Google 뉴스 RSS
]
DEFAULT = {a["id"]: a["limit"] for a in APIS}
LIMITED = {a["id"] for a in APIS if a["limit"] is not None}


class LimitReached(Exception):
    """오늘 상한이 찼다 — 부르지 않았음 (캐시에 남지 않게 예외로)"""


_lock = threading.Lock()
_db = None
_limits = {}          # 캐시: api → 값 (DB에 바뀐 값이 있으면)
_last_prune = 0.0


def _path():
    p = os.environ.get("USAGE_DB", "/data/usage.db")
    if p != ":memory:" and not os.path.isdir(os.path.dirname(p) or "."):
        return ":memory:"
    return p


def _conn():
    global _db
    if _db is None:
        _db = sqlite3.connect(_path(), check_same_thread=False, isolation_level=None)
        _db.execute("PRAGMA journal_mode=WAL") if _path() != ":memory:" else None
        _db.executescript("""
            CREATE TABLE IF NOT EXISTS calls (ts REAL NOT NULL, api TEXT NOT NULL, status TEXT NOT NULL, ms INTEGER NOT NULL);
            CREATE INDEX IF NOT EXISTS calls_api_ts ON calls(api, ts);
            CREATE INDEX IF NOT EXISTS calls_ts ON calls(ts);
            CREATE TABLE IF NOT EXISTS limits (api TEXT PRIMARY KEY, value INTEGER NOT NULL);
            CREATE TABLE IF NOT EXISTS limit_changes (ts REAL NOT NULL, who TEXT NOT NULL, api TEXT NOT NULL, old INTEGER, new INTEGER NOT NULL);
        """)
        for api, value in _db.execute("SELECT api, value FROM limits"):
            _limits[api] = value
    return _db


def reset(path=":memory:"):
    """테스트용: 새 DB로"""
    global _db
    with _lock:
        if _db is not None:
            _db.close()
        _db = None
        _limits.clear()
        os.environ["USAGE_DB"] = path


def day_start(now=None):
    """한국 시간 오늘 0시 (epoch 초)"""
    d = datetime.datetime.fromtimestamp(now or time.time(), KST)
    return d.replace(hour=0, minute=0, second=0, microsecond=0).timestamp()


def month_start(now=None):
    d = datetime.datetime.fromtimestamp(now or time.time(), KST)
    return d.replace(day=1, hour=0, minute=0, second=0, microsecond=0).timestamp()


def limit_of(api):
    with _lock:
        _conn()
        return _limits.get(api, DEFAULT.get(api))


def used_today(api):
    with _lock:
        return _conn().execute("SELECT COUNT(*) FROM calls WHERE api=? AND ts>=? AND status!='limit'", (api, day_start())).fetchone()[0]


def allow(api):
    """상한이 있는 API: 오늘 횟수가 상한 미만이면 True. 넘으면 'limit' 한 줄 남기고 False"""
    limit = limit_of(api)
    if limit is None:
        return True
    if used_today(api) >= limit:
        record(api, "limit", None)
        return False
    return True


def record(api, status, t0):
    """t0 = 부르기 직전 time.time() (상한으로 막힌 것은 None → 0ms)"""
    global _last_prune
    now = time.time()
    ms = 0 if t0 is None else int((now - t0) * 1000)
    try:
        with _lock:
            db = _conn()
            db.execute("INSERT INTO calls(ts, api, status, ms) VALUES (?,?,?,?)", (now, api, status, ms))
            if now - _last_prune > 3600:
                _last_prune = now
                db.execute("DELETE FROM calls WHERE ts<?", (now - KEEP_DAYS * 86400,))
    except sqlite3.Error:
        pass  # 기록이 실패해도 답은 이어지게


def set_limit(api, value, who):
    """상한 바꾸기 → (old, new). api·값이 틀리면 ValueError"""
    if api not in LIMITED:
        raise ValueError("unknown api")
    if not isinstance(value, int) or isinstance(value, bool) or not LIMIT_MIN <= value <= LIMIT_MAX:
        raise ValueError("limit must be an integer 0-10000")
    old = limit_of(api)
    with _lock:
        db = _conn()
        db.execute("INSERT INTO limits(api, value) VALUES (?,?) ON CONFLICT(api) DO UPDATE SET value=excluded.value", (api, value))
        db.execute("INSERT INTO limit_changes(ts, who, api, old, new) VALUES (?,?,?,?,?)", (time.time(), str(who)[:80], api, old, value))
        _limits[api] = value
    return old, value


def summary(now=None):
    """운영 페이지 한 번에: API별 오늘·이번 달·마지막 사용, 오늘 시간대별, 최근 30일, 최근 호출 50, 상한 변경 20"""
    now = now or time.time()
    d0, m0 = day_start(now), month_start(now)
    days0 = day_start(now) - 29 * 86400
    with _lock:
        db = _conn()
        today = dict(db.execute("SELECT api, COUNT(*) FROM calls WHERE ts>=? AND status!='limit' GROUP BY api", (d0,)).fetchall())
        blocked = dict(db.execute("SELECT api, COUNT(*) FROM calls WHERE ts>=? AND status='limit' GROUP BY api", (d0,)).fetchall())
        errors = dict(db.execute("SELECT api, COUNT(*) FROM calls WHERE ts>=? AND status='error' GROUP BY api", (d0,)).fetchall())
        month = dict(db.execute("SELECT api, COUNT(*) FROM calls WHERE ts>=? AND status!='limit' GROUP BY api", (m0,)).fetchall())
        last = dict(db.execute("SELECT api, MAX(ts) FROM calls WHERE status!='limit' GROUP BY api").fetchall())
        hourly_rows = db.execute("SELECT api, CAST((ts-?)/3600 AS INTEGER) h, COUNT(*) FROM calls WHERE ts>=? AND status!='limit' GROUP BY api, h",
                                 (d0, d0)).fetchall()
        daily_rows = db.execute("SELECT api, CAST((ts-?)/86400 AS INTEGER) d, COUNT(*) FROM calls WHERE ts>=? AND status!='limit' GROUP BY api, d",
                                (days0, days0)).fetchall()
        recent = db.execute("SELECT ts, api, status, ms FROM calls ORDER BY ts DESC LIMIT 50").fetchall()
        changes = db.execute("SELECT ts, who, api, old, new FROM limit_changes ORDER BY ts DESC LIMIT 20").fetchall()
        limits = {a["id"]: _limits.get(a["id"], a["limit"]) for a in APIS}
    hourly = {a["id"]: [0] * 24 for a in APIS}
    for api, h, n in hourly_rows:
        if api in hourly and 0 <= h < 24:
            hourly[api][h] = n
    dates = [datetime.datetime.fromtimestamp(days0 + i * 86400 + 3600, KST).strftime("%Y-%m-%d") for i in range(30)]
    daily = {a["id"]: [0] * 30 for a in APIS}
    for api, d, n in daily_rows:
        if api in daily and 0 <= d < 30:
            daily[api][d] = n
    return {
        "now": now, "day": datetime.datetime.fromtimestamp(now, KST).strftime("%Y-%m-%d"),
        "apis": [{"id": a["id"], "limit": limits[a["id"]], "default_limit": a["limit"], "free_month": a["free_month"],
                  "today": today.get(a["id"], 0), "today_errors": errors.get(a["id"], 0), "today_blocked": blocked.get(a["id"], 0),
                  "month": month.get(a["id"], 0), "last": last.get(a["id"])} for a in APIS],
        "hourly": hourly, "dates": dates, "daily": daily,
        "recent": [{"ts": t, "api": a, "status": s, "ms": m} for t, a, s, m in recent],
        "changes": [{"ts": t, "who": w, "api": a, "old": o, "new": n} for t, w, a, o, n in changes],
    }
