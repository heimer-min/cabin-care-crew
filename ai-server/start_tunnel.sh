#!/bin/sh
# (예비) 젯슨에 Cloudflare 임시 터널을 띄운다 (Mac 프로젝트 폴더에서: sh ai-server/start_tunnel.sh)
# v4.12부터 기본 공개 주소는 Tailscale Funnel 고정 주소(JETSON_SETUP.md 7장). 이 터널은 Funnel이 안 될 때만.
# 계정 없이 https://무작위.trycloudflare.com 주소가 생기고, 젯슨 AI 서버(:8787)로 연결된다.
# 재부팅해도 자동으로 다시 켜지지만(--restart unless-stopped) 그때마다 주소가 바뀐다
# → 이 터널을 쓸 때는 python3 ai-server/publish_url.py --cloudflare 로 새 주소를 Supabase에 등록.
set -e
. "$(cd "$(dirname "$0")" && pwd)/jetson_host.sh"   # 집이면 192.168.50.2, 밖이면 Tailscale hi-xavier
HOST=$JETSON
ssh "$HOST" "docker pull -q cloudflare/cloudflared:2024.12.2 >/dev/null && \
  (docker rm -f cabin-tunnel >/dev/null 2>&1 || true) && \
  docker run -d --name cabin-tunnel --restart unless-stopped --network host \
    cloudflare/cloudflared:2024.12.2 tunnel --no-autoupdate --url http://127.0.0.1:8787 >/dev/null && \
  for i in \$(seq 1 30); do u=\$(docker logs cabin-tunnel 2>&1 | grep -o 'https://[a-z0-9-]*\.trycloudflare\.com' | tail -1); [ -n \"\$u\" ] && break; sleep 1; done; \
  echo \"터널 주소: \$u\""
echo "다음: python3 ai-server/publish_url.py --cloudflare  (앱이 이 주소를 쓰도록 등록)"
