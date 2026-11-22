#!/bin/sh
# Cloudflare 고정 터널을 젯슨에 띄우기 (v4.14) — Mac 프로젝트 폴더에서:  sh ai-server/cf_tunnel.sh
#   Cloudflare 대시보드 Zero Trust → Networks → Tunnels 에서 만든 터널의 토큰을 물어본다(화면에 안 보임, 저장소·채팅에 남기지 않음).
#   토큰은 젯슨의 컨테이너 설정에만 들어간다. 컨테이너 cabin-cf, 재부팅 자동 시작.
#   어느 주소를 어느 서버로 보낼지는 대시보드 터널의 Public Hostname에서:
#     ai.<도메인>      → http://localhost:8787  (고객 앱용 cabin-ai, 포트폴리오 DB)
#     ai-demo.<도메인> → http://localhost:8788  (시연용 cabin-ai-demo, 시연 DB)
# Funnel(https://hi-xavier.taild87456.ts.net)은 예비로 그대로 둔다. 끄기: ssh 젯슨 'docker rm -f cabin-cf'
set -e
DIR=$(cd "$(dirname "$0")" && pwd)
. "$DIR/jetson_host.sh"
ssh -t "$JETSON" 'printf "대시보드의 설치 명령(복사 버튼) 또는 토큰을 붙여 넣고 Enter (화면에 보이지 않습니다): "; stty -echo; read T; stty echo; echo
  case "$T" in *--token*) T=${T##*--token}; T=$(echo $T | cut -d" " -f1) ;; esac   # 명령 전체면 --token 뒤 값만
  [ ${#T} -gt 50 ] || { echo "토큰이 너무 짧습니다 (${#T}자 받음, 보통 150자 이상) — 화면 글자를 드래그하지 말고 명령 칸 오른쪽 복사 버튼으로 복사해 붙여 넣으세요"; exit 1; }
  echo "받은 길이: ${#T}자"
  docker rm -f cabin-cf >/dev/null 2>&1 || true
  docker run -d --name cabin-cf --restart unless-stopped --network host -e TUNNEL_TOKEN="$T" \
    cloudflare/cloudflared:2026.11.1 tunnel --no-autoupdate run >/dev/null
  unset T
  echo "연결 확인 중…"; sleep 8
  if docker logs cabin-cf 2>&1 | grep -q "Registered tunnel connection"; then
    echo "✅ Cloudflare 터널 연결됨: $(docker logs cabin-cf 2>&1 | grep -o "location=[a-z0-9]*" | sort -u | tr "\n" " ")"
  else
    echo "❌ 연결 안 됨 — 마지막 기록:"; docker logs --tail 8 cabin-cf 2>&1
  fi'
