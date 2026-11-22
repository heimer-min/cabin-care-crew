#!/bin/sh
# (시연 브랜치) 좌석 QR 사이트 만들기 — UI_SPEC 7.5
#   build/qr-site/        HTML 티켓 화면 (qr-web/ + 승객 웹의 7개 언어 사전 i18n.js)
#   build/qr-site/app/    Flutter 요청 화면 (고객 앱 웹 빌드, 타입 D)
# 프로젝트 폴더에서:  sh tool/build_qr_site.sh
# 로컬 확인: 미리보기 설정 demo-qr-app (포트 5177) / 배포: npx wrangler@4 deploy (wrangler.jsonc → https://qr.dejavahi.com)
set -e
cd "$(dirname "$0")/.."
OUT=build/qr-site
(cd passenger_app && flutter build web --release --base-href /app/ --dart-define-from-file=../config/types/typeD.json)
rm -rf "$OUT"
mkdir -p "$OUT/app"
cp -R passenger_app/build/web/. "$OUT/app/"
cp -R qr-web/. "$OUT/"
cp passenger-web/i18n.js "$OUT/i18n.js"
sh tool/minify_qr_site.sh   # 배포 사본만 압축(주석 빼고 이름 짧게) — 원본 qr-web/는 그대로
echo "✓ $OUT (티켓 화면 index.html + 요청 화면 app/)"
