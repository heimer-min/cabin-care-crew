#!/bin/sh
# AI API 서버를 젯슨에 배포 (Mac 프로젝트 폴더에서: sh ai-server/deploy.sh)
# 코드 복사 → 이미지 빌드 → 컨테이너 교체. 재부팅해도 자동으로 다시 켜짐(--restart unless-stopped)
set -e
HOST=${JETSON:-hi_xavier@192.168.50.2}
DIR=$(cd "$(dirname "$0")" && pwd)
SUPABASE_URL=$(grep -o "https://[a-z0-9]*\.supabase\.co" "$DIR/../packages/cabin_core/lib/config.dart" | head -1)
SUPABASE_KEY=$(grep -o "sb_publishable_[A-Za-z0-9_]*" "$DIR/../packages/cabin_core/lib/config.dart" | head -1)
ssh "$HOST" "mkdir -p ~/cabin-ai"
scp -q "$DIR/app.py" "$DIR/assistant.py" "$DIR/catalog.json" "$DIR/requirements.txt" "$DIR/Dockerfile" "$HOST:~/cabin-ai/"
ssh "$HOST" "cd ~/cabin-ai && docker build -q -t cabin-ai . && (docker rm -f cabin-ai >/dev/null 2>&1 || true) && \
  docker run -d --name cabin-ai --restart unless-stopped --network host \
    -e SUPABASE_URL=$SUPABASE_URL -e SUPABASE_KEY=$SUPABASE_KEY -e MODEL=qwen2.5:7b cabin-ai && \
  sleep 4 && curl -s http://127.0.0.1:8787/health"
echo
