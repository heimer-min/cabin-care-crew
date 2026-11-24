#!/bin/sh
# AI API 서버를 젯슨에 배포 (Mac 프로젝트 폴더에서: sh ai-server/deploy.sh)
# 코드 복사 → 이미지 빌드 → 컨테이너 교체. 재부팅해도 자동으로 다시 켜짐(--restart unless-stopped)
#
# 젯슨에는 AI 서버가 두 개 (v4.13) — AI 모델(Ollama)은 하나를 같이 쓰고, 서버는 각자 다른 Supabase를 본다
#   sh ai-server/deploy.sh                 고객 앱용 cabin-ai      :8787 → https://ai.dejavahi.com (Cloudflare 터널)
#                                          이 폴더의 packages/cabin_core/lib/config.dart (main = 포트폴리오 DB)
#   sh ai-server/deploy.sh --demo          QR 웹 시연용 cabin-ai-demo :8788 → https://ai-demo.dejavahi.com
#                                          시연 브랜치(origin/demo-paris)의 config.dart = 시연용 Supabase
#   sh ai-server/deploy.sh --all           코드를 고쳤을 때: 위 두 개를 차례로
#   sh ai-server/deploy.sh --config 파일    고객 앱용 자리에 그 config.dart로
# 한쪽을 배포해도 다른 쪽은 멈추지 않는다. 어느 DB인지는 끝에 나오는 /health 의 "supabase" 값으로 확인
set -e
DIR=$(cd "$(dirname "$0")" && pwd)
CONFIG_TEXT=$(cat "$DIR/../packages/cabin_core/lib/config.dart")
WHICH="이 폴더 config.dart"
NAME=cabin-ai
PORT=8787
SECRETS=0
GENERAL=0                 # 두 트랙(분류·일반 대화, v4.14) — 시연용만 켬
CATALOG=catalog.json      # 서비스 목록 (시연용은 catalog_demo.json — 시연 브랜치 목록, catalog_from_dart.py로 만듦)
case "$1" in
  --all)
    sh "$0" && sh "$0" --demo
    exit ;;
  --demo)
    git -C "$DIR/.." fetch -q origin demo-paris 2>/dev/null || echo "(origin 가져오기 실패 — 마지막으로 받은 origin/demo-paris 사용)" >&2
    CONFIG_TEXT=$(git -C "$DIR/.." show origin/demo-paris:packages/cabin_core/lib/config.dart)
    WHICH="시연 브랜치 origin/demo-paris"
    NAME=cabin-ai-demo
    PORT=8788
    CATALOG=catalog_demo.json
    GENERAL=1
    SECRETS=1   # 장소 검색 키 (ai-server/set_key.sh로 젯슨 ~/cabin-ai/secrets.env에 넣은 것)
    # 시연 브랜치(origin)의 목록과 catalog_demo.json이 다르면 알림 (시연 쪽에서 목록을 바꾸고 아직 푸시 전일 수 있어 막지는 않음)
    TMP=$(mktemp)
    if git -C "$DIR/.." show origin/demo-paris:packages/cabin_core/lib/service_catalog.dart > "$TMP.dart" 2>/dev/null \
       && python3 "$DIR/catalog_from_dart.py" "$TMP.dart" "$TMP.json" >/dev/null \
       && ! cmp -s "$TMP.json" "$DIR/catalog_demo.json"; then
      echo "⚠️  origin/demo-paris 의 서비스 목록이 catalog_demo.json 과 다릅니다 (지금은 catalog_demo.json 으로 배포)." >&2
      echo "    맞추려면: python3 ai-server/catalog_from_dart.py <시연 브랜치 service_catalog.dart> ai-server/catalog_demo.json" >&2
    fi
    rm -f "$TMP" "$TMP.dart" "$TMP.json" ;;
  --config)
    CONFIG_TEXT=$(cat "$2"); WHICH="$2" ;;
  "") ;;
  *) echo "모르는 옵션: $1 (--demo, --all, --config 파일)" >&2; exit 1 ;;
esac
SUPABASE_URL=$(printf '%s' "$CONFIG_TEXT" | grep -o "https://[a-z0-9]*\.supabase\.co" | head -1)
SUPABASE_KEY=$(printf '%s' "$CONFIG_TEXT" | grep -o "sb_publishable_[A-Za-z0-9_-]*" | head -1)
[ -n "$SUPABASE_URL" ] && [ -n "$SUPABASE_KEY" ] || { echo "Supabase 주소·공개 키를 못 찾음 ($WHICH)" >&2; exit 1; }
echo "$NAME (:$PORT) → Supabase: $SUPABASE_URL ($WHICH), 목록 $CATALOG, 두 트랙 GENERAL=$GENERAL" >&2
. "$DIR/jetson_host.sh"   # 집이면 192.168.50.2, 밖이면 Tailscale hi-xavier
HOST=$JETSON
ssh "$HOST" "mkdir -p ~/cabin-ai"
# 운영 페이지가 로그인하는 Supabase (관리자 확인, v4.14 AI 사용량) — 두 서버 모두 같은 곳
ADMIN_URL=$(grep -o "https://[a-z0-9]*\.supabase\.co" "$DIR/../admin-web/src/shared/supabase.json" | head -1)
ADMIN_KEY=$(grep -o "sb_publishable_[A-Za-z0-9_-]*" "$DIR/../admin-web/src/shared/supabase.json" | head -1)
[ -n "$ADMIN_URL" ] && [ -n "$ADMIN_KEY" ] || { echo "운영 페이지 Supabase 주소·공개 키를 못 찾음 (admin-web/src/shared/supabase.json)" >&2; exit 1; }
ssh "$HOST" "mkdir -p ~/cabin-ai/data/$NAME"
scp -q "$DIR/app.py" "$DIR/assistant.py" "$DIR/general.py" "$DIR/usage.py" "$DIR/faq_aviation.json" "$DIR/catalog.json" "$DIR/catalog_demo.json" "$DIR/requirements.txt" "$DIR/Dockerfile" "$HOST:~/cabin-ai/"
ssh "$HOST" "cd ~/cabin-ai && docker build -q -t cabin-ai . && (docker rm -f $NAME >/dev/null 2>&1 || true) && \
  docker run -d --name $NAME --restart unless-stopped --network host -e PORT=$PORT -e CATALOG_FILE=$CATALOG -e GENERAL=$GENERAL \$( [ $SECRETS = 1 ] && [ -f ~/cabin-ai/secrets.env ] && echo --env-file ~/cabin-ai/secrets.env ) \
    -v ~/cabin-ai/data/$NAME:/data -e ADMIN_SUPABASE_URL=$ADMIN_URL -e ADMIN_SUPABASE_KEY=$ADMIN_KEY \
    -e SUPABASE_URL=$SUPABASE_URL -e SUPABASE_KEY=$SUPABASE_KEY -e MODEL=qwen2.5:7b cabin-ai && \
  sleep 4 && curl -s http://127.0.0.1:$PORT/health"
echo
