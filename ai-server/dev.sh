#!/bin/sh
# 지시문·서버 코드를 고치며 바로 시험하기 (v4.13) — Mac 프로젝트 폴더에서:  sh ai-server/dev.sh
#   이 Mac에서 AI 서버를 띄우고(파일을 저장하면 자동으로 다시 읽음), 모델은 젯슨 Ollama를 SSH 터널로 빌려 쓴다.
#   브라우저에 시험 화면 http://localhost:8790/playground 가 열린다. 끝내기: 이 터미널에서 Ctrl-C
#   기본은 시연 DB(origin/demo-paris 설정, KE901 인천→파리), --portfolio 면 이 폴더 config.dart(포트폴리오 DB)
# 젯슨의 두 서버(고객 앱·시연)는 그대로 돈다. 마음에 들면 bench.py로 점검한 뒤 sh ai-server/deploy.sh --all
set -e
DIR=$(cd "$(dirname "$0")" && pwd)
PORT=8790
TUNNEL=11435
VENV="$HOME/.cache/cabin-ai-dev-venv"   # 저장소 밖 (fastapi·uvicorn)

if [ "$1" = "--portfolio" ]; then
  CONFIG_TEXT=$(cat "$DIR/../packages/cabin_core/lib/config.dart"); WHICH="포트폴리오 DB"; CATALOG=catalog.json; GENERAL=0
else
  git -C "$DIR/.." fetch -q origin demo-paris 2>/dev/null || true
  CONFIG_TEXT=$(git -C "$DIR/.." show origin/demo-paris:packages/cabin_core/lib/config.dart); WHICH="시연 DB"; CATALOG=catalog_demo.json; GENERAL=1
fi
SUPABASE_URL=$(printf '%s' "$CONFIG_TEXT" | grep -o "https://[a-z0-9]*\.supabase\.co" | head -1)
SUPABASE_KEY=$(printf '%s' "$CONFIG_TEXT" | grep -o "sb_publishable_[A-Za-z0-9_-]*" | head -1)

if [ ! -x "$VENV/bin/uvicorn" ]; then
  echo "처음 한 번: 파이썬 패키지 설치 ($VENV)…"
  python3 -m venv "$VENV" && "$VENV/bin/pip" install -q -r "$DIR/requirements.txt"
fi

if lsof -nP -iTCP:$PORT -sTCP:LISTEN >/dev/null 2>&1 || lsof -nP -iTCP:$TUNNEL -sTCP:LISTEN >/dev/null 2>&1; then
  echo "시험 서버가 이미 켜져 있습니다 → 브라우저에서 http://localhost:$PORT/playground 를 여세요." >&2
  echo "(다시 켜려면 그 터미널에서 Ctrl-C로 끈 뒤 실행)" >&2
  exit 1
fi

. "$DIR/jetson_host.sh"
# 젯슨 Ollama(젯슨 안 127.0.0.1:11434)를 이 Mac의 127.0.0.1:11435로
ssh -N -o ExitOnForwardFailure=yes -L $TUNNEL:127.0.0.1:11434 "$JETSON" &
SSH_PID=$!
trap 'kill $SSH_PID 2>/dev/null' EXIT INT TERM
sleep 2
kill -0 $SSH_PID 2>/dev/null || { echo "젯슨 터널 실패 — 젯슨이 켜져 있는지, 집 밖이면 Mac Tailscale이 켜져 있는지 확인" >&2; exit 1; }

# 장소 검색 키는 젯슨에만 있다 → 이번 실행 동안만 환경변수로 (Mac 파일에 남기지 않음)
if [ "$GENERAL" = 1 ]; then
  KEYS=$(ssh -o BatchMode=yes "$JETSON" 'cat ~/cabin-ai/secrets.env 2>/dev/null' || true)
  KAKAO_REST_KEY=$(printf '%s\n' "$KEYS" | sed -n 's/^KAKAO_REST_KEY=//p'); export KAKAO_REST_KEY
  GOOGLE_PLACES_KEY=$(printf '%s\n' "$KEYS" | sed -n 's/^GOOGLE_PLACES_KEY=//p'); export GOOGLE_PLACES_KEY
  unset KEYS
fi
echo "AI 시험 서버: http://localhost:$PORT/playground  ($WHICH, 목록 $CATALOG, 모델은 젯슨)"
[ -n "$NO_OPEN" ] || (sleep 3; open "http://localhost:$PORT/playground" 2>/dev/null || echo "→ 브라우저가 저절로 안 열리면 주소창에 http://localhost:$PORT/playground 를 직접 입력하세요" >&2) &
cd "$DIR"
SUPABASE_URL=$SUPABASE_URL SUPABASE_KEY=$SUPABASE_KEY OLLAMA_URL=http://127.0.0.1:$TUNNEL PLAYGROUND=1 CATALOG_FILE=$CATALOG GENERAL=$GENERAL \
  RATE_PER_MIN=1000 QR_IP_PER_MIN=1000 QR_TAIL_PER_MIN=1000 \
  "$VENV/bin/uvicorn" app:app --host 127.0.0.1 --port $PORT --reload
