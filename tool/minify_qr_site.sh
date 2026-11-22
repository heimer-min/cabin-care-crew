#!/bin/sh
# (시연 브랜치) 배포용 QR 사이트의 티켓 화면 코드를 압축 — 주석·빈칸을 빼고 변수 이름을 짧게 (보는 모습·동작은 같음)
#   원본(qr-web/)은 그대로 두고 build/qr-site/ 사본만 바꾼다. Flutter 요청 화면(app/)은 이미 압축돼 있어 건드리지 않음
#   build_qr_site.sh 가 마지막에 부름. 따로: 프로젝트 폴더에서  sh tool/minify_qr_site.sh
set -e
cd "$(dirname "$0")/.."
OUT=build/qr-site
TERSER="npx -y terser@5.36.0"
HTMLMIN="npx -y html-minifier-terser@7.2.0"

for f in sky.js i18n.js config.js; do
  $TERSER "$OUT/$f" --compress --mangle --comments false -o "$OUT/$f.min"
  mv "$OUT/$f.min" "$OUT/$f"
done

# HTML 안의 <style>·<script>도 함께. 줄바꿈 빈칸은 하나로 줄이되 글자 사이 빈칸은 남김(conservative)
#   여러 줄짜리 <script>는 먼저 (()=>{ … })() 로 감싸 이름을 그 안에 가둠 → 맨 위 이름까지 짧게 바뀌어도
#   같은 페이지의 다른 스크립트와 겹치지 않음(맨 위 이름을 그냥 줄이면 둘 다 'a'가 되어 화면이 멈췄음)
for f in index.html demo.html; do
  python3 -c 'import re,sys; p=sys.argv[1]; s=open(p,encoding="utf-8").read(); open(p,"w",encoding="utf-8").write(re.sub(r"<script>\n(.*?)</script>", lambda m: "<script>\n(()=>{\n"+m.group(1)+"\n})();\n</script>", s, flags=re.S))' "$OUT/$f"
  $HTMLMIN "$OUT/$f" --collapse-whitespace --conservative-collapse --remove-comments \
    --minify-css true --minify-js '{"compress":true,"mangle":true,"format":{"comments":false}}' -o "$OUT/$f.min"
  mv "$OUT/$f.min" "$OUT/$f"
done
echo "✓ 압축: $OUT/{index.html,demo.html,sky.js,i18n.js,config.js}"
