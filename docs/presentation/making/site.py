# 요소별 제작 정리 페이지를 인터넷용으로 모으기 → making/site/ (cabin-care-making.dejavahi.com)
# 실행: python3 docs/presentation/making/site.py   (먼저 make_items_page.py로 build_items.html을 만들 것)
# 올리기: cd docs/presentation/making && npx wrangler@4 deploy
import os, re, shutil
HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.dirname(HERE)
OUT = os.path.join(HERE, "site")
shutil.rmtree(OUT, ignore_errors=True)
os.makedirs(os.path.join(OUT, "images"))
page = open(os.path.join(SRC, "build_items.html"), encoding="utf-8").read()
page = re.sub(r"<!--EDIT-->.*?<!--/EDIT-->", "", page, flags=re.S)  # 인터넷 판에는 글 고치기 없음
used = sorted(set(re.findall(r'src="images/([^"]+)"', page)))
for n in used:
    shutil.copy(os.path.join(SRC, "images", n), os.path.join(OUT, "images", n))
open(os.path.join(OUT, "index.html"), "w", encoding="utf-8").write(page)
open(os.path.join(OUT, "robots.txt"), "w").write("User-agent: *\nDisallow: /\n")
print("site/ 준비 완료: index.html + 사진", len(used), "장")
