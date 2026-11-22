#!/bin/sh
# 장소 검색 API 키를 젯슨에만 넣기 (v4.14) — Mac 프로젝트 폴더에서:
#   sh ai-server/set_key.sh kakao     카카오 디벨로퍼스 → 앱 → 앱 키의 'REST API 키'
#   sh ai-server/set_key.sh google    Google Cloud → API 및 서비스 → 사용자 인증 정보의 API 키 (Places API (New)만 허용)
# 키는 화면에 안 보이게 받아, 젯슨에서 실제로 한 번 검색해 맞는지 확인한 뒤 ~/cabin-ai/secrets.env (권한 600)에만 저장한다.
# 저장소·채팅·Mac에는 남기지 않는다. 시연용 AI 서버가 이 파일을 읽으므로 넣은 뒤 sh ai-server/deploy.sh --demo
set -e
case "$1" in
  kakao)  NAME=KAKAO_REST_KEY ;;
  google) NAME=GOOGLE_PLACES_KEY ;;
  *) echo "쓰는 법: sh ai-server/set_key.sh kakao|google" >&2; exit 1 ;;
esac
DIR=$(cd "$(dirname "$0")" && pwd)
. "$DIR/jetson_host.sh"
ssh -t "$JETSON" "NAME=$NAME"' sh -c '\''
  printf "%s 를 붙여 넣고 Enter (화면에 보이지 않습니다): " "$NAME"; stty -echo; read K; stty echo; echo
  K=$(printf "%s" "$K" | tr -d " \r\n\t")
  [ ${#K} -ge 20 ] || { echo "키가 너무 짧습니다 (${#K}자)"; exit 1; }
  echo "받은 길이: ${#K}자 — 젯슨에서 시험 검색 중…"
  if [ "$NAME" = KAKAO_REST_KEY ]; then
    CODE=$(curl -s -o /tmp/k.json -w "%{http_code}" -G "https://dapi.kakao.com/v2/local/search/keyword.json" \
      --data-urlencode "query=인천공항 카페" -d size=1 -H "Authorization: KakaoAK $K")
  else
    CODE=$(curl -s -o /tmp/k.json -w "%{http_code}" -X POST "https://places.googleapis.com/v1/places:searchText" \
      -H "Content-Type: application/json" -H "X-Goog-Api-Key: $K" -H "X-Goog-FieldMask: places.displayName" \
      -d "{\"textQuery\":\"Eiffel Tower\",\"pageSize\":1}")
  fi
  if [ "$CODE" != 200 ]; then echo "❌ 시험 검색 실패 (HTTP $CODE): $(head -c 300 /tmp/k.json)"; rm -f /tmp/k.json; exit 1; fi
  rm -f /tmp/k.json
  mkdir -p ~/cabin-ai; touch ~/cabin-ai/secrets.env; chmod 600 ~/cabin-ai/secrets.env
  grep -v "^$NAME=" ~/cabin-ai/secrets.env > ~/cabin-ai/secrets.tmp || true
  printf "%s=%s\n" "$NAME" "$K" >> ~/cabin-ai/secrets.tmp
  mv ~/cabin-ai/secrets.tmp ~/cabin-ai/secrets.env; chmod 600 ~/cabin-ai/secrets.env
  unset K
  echo "✅ $NAME 저장 (젯슨 ~/cabin-ai/secrets.env). 이제 sh ai-server/deploy.sh --demo"
'\'''
