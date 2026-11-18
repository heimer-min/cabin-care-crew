"""AI API 서버 점검 (Mac에서):  python3 ai-server/test_api.py [주소]
주소를 안 주면 집 와이파이의 http://192.168.50.2:8787, 안 되면 Tailscale의 http://hi-xavier:8787 (바깥 터널 주소를 줘도 됨)

테스트 회원(tool/.test_accounts.json, 저장소 제외)으로 로그인해 실제 서버를 부른다.
- 'ui' 회원: ZZ801 티켓이 있는 회원 / 'a' 회원: 그 티켓의 주인이 아닌 회원
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def _default_api():
    for url in ("http://192.168.50.2:8787", "http://hi-xavier:8787"):
        try:
            urllib.request.urlopen(url + "/health", timeout=3)
            return url
        except Exception:
            pass
    return "http://192.168.50.2:8787"


API = sys.argv[1] if len(sys.argv) > 1 else _default_api()
CONF = open(os.path.join(ROOT, "packages/cabin_core/lib/config.dart"), encoding="utf-8").read()
SUPABASE_URL = CONF.split("supabaseUrl = '")[1].split("'")[0]
SUPABASE_KEY = CONF.split("supabaseKey = '")[1].split("'")[0]
ACCOUNTS = json.load(open(os.path.join(ROOT, "tool/.test_accounts.json"), encoding="utf-8"))
failed = 0


def check(name, ok, detail=""):
    global failed
    print(("✅ " if ok else "❌ ") + name + ("" if ok or not detail else "  → " + str(detail)[:200]))
    failed += 0 if ok else 1


def http(method, url, body=None, headers=None):
    req = urllib.request.Request(url, data=json.dumps(body).encode() if body is not None else None, method=method,
                                 headers={"Content-Type": "application/json", **(headers or {})})
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            return r.status, json.load(r)
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}")


def login(key):
    acc = ACCOUNTS[key]
    _, res = http("POST", SUPABASE_URL + "/auth/v1/token?grant_type=password",
                  {"email": acc["email"], "password": acc["password"]}, {"apikey": SUPABASE_KEY})
    return res["access_token"]


def assist(token, message, booking_id=None, lang="ko"):
    h = {"Authorization": "Bearer " + token} if token else {}
    return http("POST", API + "/v1/assist", {"message": message, "lang": lang, "booking_id": booking_id}, h)


code, h = http("GET", API + "/health")
check("health: 모델 준비됨 (" + API + ")", code == 200 and h.get("ok"), h)

code, _ = assist(None, "커피 주세요")
check("로그인 없이 → 401", code == 401, code)
code, _ = assist("not-a-real-token", "커피 주세요")
check("가짜 토큰 → 401", code == 401, code)

ui, other = login("ui"), login("a")
_, rows = http("GET", SUPABASE_URL + "/rest/v1/bookings?select=id,seat,flight_uid&flight_uid=eq.ZZ801-20261119&status=eq.confirmed",
               headers={"apikey": SUPABASE_KEY, "Authorization": "Bearer " + ui})
booking = rows[0]["id"] if rows else None
check("테스트 회원 'ui'의 ZZ801 티켓 찾음", booking is not None, rows)

code, _ = assist(ui, "가" * 501)
check("501자 메시지 → 422", code == 422, code)

code, r = assist(ui, "커피 두 잔이랑 담요 하나 주세요", booking)
got = {(i["category"], i["item"]): i["quantity"] for i in r.get("items", [])}
check("요청 해석: 커피 ×2 · 담요 (" + str(r.get("timing", {}).get("seconds")) + "초)", code == 200 and got == {("drink", "커피"): 2, ("comfort", "담요"): 1}, r)

code, r = assist(ui, "When do we arrive?", booking, "en")
check("내 티켓 항공편으로 답: 도착 9:25 AM (영어로)", code == 200 and "9:25" in r.get("reply", "") and not any("가" <= c <= "힣" for c in r.get("reply", "")), r.get("reply"))

code, r = assist(other, "도착은 몇 시예요? 제 좌석은요?", booking)
check("남의 티켓 번호를 보내면 그 항공편·좌석을 모름", code == 200 and "30A" not in r.get("reply", "") and "9:25" not in r.get("reply", "") and "09:25" not in r.get("reply", ""), r.get("reply"))

# 횟수 제한: 'a' 회원은 위에서 1회 → 9회 더 하면 10회, 그다음은 429
codes = []
for i in range(10):
    c, _ = assist(other, "hi", None, "en")
    codes.append(c)
    if c == 429:
        break
check("1분 10회 넘으면 429", codes[-1] == 429 and codes.count(200) == 9, codes)

print("\n모두 통과" if failed == 0 else "\n실패 {}건".format(failed))
sys.exit(1 if failed else 0)
