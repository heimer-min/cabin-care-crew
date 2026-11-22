#!/bin/sh
# 젯슨 Ollama 동시 처리 수 바꾸기 (v4.14) — Mac 프로젝트 폴더에서:  sh ai-server/parallel.sh 3   (되돌리기: … 1)
#   OLLAMA_NUM_PARALLEL은 Ollama가 켜질 때만 읽어서, 바꾸면 Ollama를 다시 켠다 → 두 AI 서버가 10~20초 멈춘다.
#   젯슨 sudo 비밀번호를 한 번 묻는다. 설정 파일: /etc/systemd/system/ollama.service.d/parallel.conf (1이면 지움 = 기본값)
#   다시 켠 뒤 모델을 미리 올려 둔다(첫 질문이 느리지 않게, num_ctx는 AI 서버와 같은 4096).
set -e
N=${1:-}
case "$N" in 1|2|3|4) ;; *) echo "쓰는 법: sh ai-server/parallel.sh 1|2|3|4" >&2; exit 1 ;; esac
DIR=$(cd "$(dirname "$0")" && pwd)
. "$DIR/jetson_host.sh"
ssh -t "$JETSON" "set -e
  D=/etc/systemd/system/ollama.service.d
  if [ $N = 1 ]; then sudo rm -f \$D/parallel.conf; else
    sudo mkdir -p \$D
    printf '[Service]\nEnvironment=OLLAMA_NUM_PARALLEL=$N\n' | sudo tee \$D/parallel.conf >/dev/null
  fi
  sudo systemctl daemon-reload && sudo systemctl restart ollama
  echo 'Ollama 다시 켜는 중…'; sleep 4
  curl -s localhost:11434/api/chat -d '{\"model\":\"qwen2.5:7b\",\"stream\":false,\"keep_alive\":\"24h\",\"options\":{\"num_ctx\":4096,\"num_predict\":1},\"messages\":[{\"role\":\"user\",\"content\":\"hi\"}]}' >/dev/null
  echo \"✅ OLLAMA_NUM_PARALLEL=$N 적용, 모델 올림: \$(systemctl show ollama --property=Environment | grep -o 'OLLAMA_NUM_PARALLEL=[0-9]*' || echo '기본값(1)')\"
  curl -s localhost:8787/health; echo; curl -s localhost:8788/health; echo"
