"""젯슨 AI 서버의 공개 주소를 Supabase app_config.ai_url 에 등록 (Mac 프로젝트 폴더에서):
    python3 ai-server/publish_url.py               # Tailscale Funnel 고정 주소 등록 (기본, v4.12)
    python3 ai-server/publish_url.py --cloudflare  # 예비: Cloudflare 임시 터널 주소 등록
    python3 ai-server/publish_url.py --off         # AI 끄기(빈 값)

Funnel 주소(https://hi-xavier.<tailnet>.ts.net)는 재부팅해도 바뀌지 않는다 → 처음 한 번만 등록하면 된다.
누구나(Tailscale 가입 없이) 열 수 있는 공개 주소다. 켜는 법은 ai-server/JETSON_SETUP.md.
Cloudflare 임시 터널은 다시 켜질 때마다 주소가 바뀌므로 예비로만 쓴다.
secret 키 없이, 승무원 계정 crew01(tool/.crew_accounts.json, 저장소 제외)로 로그인해 set_app_config 함수를 부른다.
"""
import json
import os
import re
import subprocess
import sys
import urllib.error
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def _jetson():
    """집 와이파이에서 192.168.50.2로 되면 그것, 아니면 Tailscale 이름 hi-xavier (jetson_host.sh와 같은 규칙)"""
    if os.environ.get("JETSON"):
        return os.environ["JETSON"]
    lan = subprocess.run(["ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=3", "hi_xavier@192.168.50.2", "true"],
                         capture_output=True).returncode == 0
    return "hi_xavier@192.168.50.2" if lan else "hi_xavier@hi-xavier"


JETSON = _jetson()
CONF = open(os.path.join(ROOT, "packages/cabin_core/lib/config.dart"), encoding="utf-8").read()
SUPABASE_URL = CONF.split("supabaseUrl = '")[1].split("'")[0]
SUPABASE_KEY = CONF.split("supabaseKey = '")[1].split("'")[0]


def http(method, url, body=None, token=None):
    req = urllib.request.Request(url, data=json.dumps(body).encode() if body is not None else None, method=method,
                                 headers={"Content-Type": "application/json", "apikey": SUPABASE_KEY,
                                          "Authorization": "Bearer " + (token or SUPABASE_KEY)})
    with urllib.request.urlopen(req, timeout=20) as r:
        return json.load(r)


def tunnel_url():
    logs = subprocess.run(["ssh", "-o", "BatchMode=yes", JETSON, "docker logs cabin-tunnel 2>&1"],
                          capture_output=True, text=True, timeout=30).stdout
    urls = re.findall(r"https://[a-z0-9-]+\.trycloudflare\.com", logs)
    return urls[-1] if urls else None  # 가장 최근 주소


def funnel_url():
    """젯슨의 Tailscale 이름(예: hi-xavier.taild87456.ts.net)과 Funnel이 켜져 있는지 확인"""
    out = subprocess.run(["ssh", "-o", "BatchMode=yes", JETSON, "tailscale status --json; echo '@@'; tailscale funnel status"],
                         capture_output=True, text=True, timeout=30).stdout
    status, _, funnel = out.partition("@@")
    name = json.loads(status)["Self"]["DNSName"].rstrip(".")
    if "127.0.0.1:8787" not in funnel:
        sys.exit("젯슨에서 Funnel이 꺼져 있습니다. ai-server/JETSON_SETUP.md의 Funnel 켜기를 보세요.")
    return "https://" + name


def main():
    value = ""
    if "--off" not in sys.argv:
        value = tunnel_url() if "--cloudflare" in sys.argv else funnel_url()
        if not value:
            sys.exit("터널 주소를 찾지 못했습니다. 젯슨에서 cabin-tunnel 컨테이너가 켜져 있는지 확인하세요.")
        try:
            with urllib.request.urlopen(value + "/health", timeout=15) as r:
                health = json.load(r)
        except Exception as e:
            sys.exit("터널 주소 {} 가 응답하지 않습니다: {}".format(value, e))
        if not health.get("ok"):
            sys.exit("AI 서버가 준비되지 않았습니다: {}".format(health))
    pw = json.load(open(os.path.join(ROOT, "tool/.crew_accounts.json"), encoding="utf-8"))["crew01"]
    token = http("POST", SUPABASE_URL + "/auth/v1/token?grant_type=password",
                 {"email": "crew01@crew.cabincare.test", "password": pw})["access_token"]
    try:
        row = http("POST", SUPABASE_URL + "/rest/v1/rpc/set_app_config", {"p_key": "ai_url", "p_value": value}, token)
    except urllib.error.HTTPError as e:
        sys.exit("등록 실패: {} {}".format(e.code, e.read().decode()[:200]))
    print("✅ app_config.ai_url = {!r} ({})".format(row["value"], row["updated_at"]))


if __name__ == "__main__":
    main()
