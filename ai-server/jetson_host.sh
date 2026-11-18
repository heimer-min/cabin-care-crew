# 젯슨 접속 주소 고르기 (deploy.sh·start_tunnel.sh가 불러 씀)
#   JETSON 을 직접 주면 그것 / 집 와이파이에서 192.168.50.2 로 바로 되면 그것 / 아니면 Tailscale 이름 hi-xavier (카페 등 집 밖)
if [ -z "$JETSON" ]; then
  if ssh -o BatchMode=yes -o ConnectTimeout=3 hi_xavier@192.168.50.2 true 2>/dev/null; then
    JETSON=hi_xavier@192.168.50.2
  else
    JETSON=hi_xavier@hi-xavier
  fi
fi
echo "젯슨: $JETSON" >&2
