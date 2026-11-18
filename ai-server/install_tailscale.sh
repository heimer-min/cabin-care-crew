#!/bin/sh
# 젯슨에 Tailscale 설치 — 집 밖(카페 등)에서도 SSH로 젯슨에 접속하기 위해 (JETSON_SETUP 8장)
# Mac 프로젝트 폴더에서:
#   scp ai-server/install_tailscale.sh hi_xavier@192.168.50.2:~/ && ssh -t hi_xavier@192.168.50.2 'sh ~/install_tailscale.sh'
# (처음 설치는 집 와이파이에서. 이후 Tailscale 이름 hi-xavier로 어디서든 ssh hi_xavier@hi-xavier)
# sudo 비밀번호는 직접 입력. 마지막에 뜨는 로그인 주소를 브라우저로 열어 Mac과 같은 Tailscale 계정으로 승인한다.
# 공유기 포트는 열지 않는다. 같은 계정에 로그인한 기기만 접속할 수 있다.
set -e
CODENAME=$(. /etc/os-release && echo "$VERSION_CODENAME")   # Ubuntu 20.04 → focal
echo "== Tailscale 공식 저장소 등록 ($CODENAME)"
curl -fsSL "https://pkgs.tailscale.com/stable/ubuntu/$CODENAME.noarmor.gpg" | sudo tee /usr/share/keyrings/tailscale-archive-keyring.gpg >/dev/null
curl -fsSL "https://pkgs.tailscale.com/stable/ubuntu/$CODENAME.tailscale-keyring.list" | sudo tee /etc/apt/sources.list.d/tailscale.list >/dev/null
echo "== 설치"
sudo apt-get update -qq
sudo apt-get install -y tailscale
sudo systemctl enable --now tailscaled
echo "== 로그인 (아래 주소를 열어 승인)"
sudo tailscale up --hostname=hi-xavier
echo "== 완료"
tailscale ip -4
