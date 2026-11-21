"""서버별 서비스 목록 만들기 (v4.13): 다른 브랜치의 service_catalog.dart → AI 서버용 목록 JSON
  python3 ai-server/catalog_from_dart.py <service_catalog.dart> ai-server/catalog_demo.json
기내식(meals)은 ai-server/catalog.json 것을 그대로 쓴다(시연 브랜치도 같음). 서비스 목록만 그 파일의 값으로.
main의 catalog.json은 지금처럼 dart run tool/export_catalog.dart 로 만든다.
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
# ServiceCategory('drink', '☕', '음료 및 다과', '물·주스·커피 등', ['생수', ...], hasQty: true),
LINE = re.compile(r"ServiceCategory\(\s*'([^']+)',\s*'([^']*)',\s*'([^']*)',\s*'[^']*',\s*\[([^\]]*)\]\s*(,\s*hasQty:\s*true)?")


def parse(text):
    out = []
    for m in LINE.finditer(text):
        items = re.findall(r"'([^']*)'", m.group(4))
        out.append({"id": m.group(1), "label": m.group(3), "emoji": m.group(2), "has_qty": bool(m.group(5)), "items": items})
    if len(out) < 3:
        raise SystemExit("서비스 목록을 못 읽음 — service_catalog.dart 모양이 바뀌었는지 확인")
    return out


if __name__ == "__main__":
    src, dst = sys.argv[1], sys.argv[2]
    base = json.load(open(os.path.join(HERE, "catalog.json"), encoding="utf-8"))
    base["services"] = parse(open(src, encoding="utf-8").read())
    with open(dst, "w", encoding="utf-8") as f:
        json.dump(base, f, ensure_ascii=False, indent=2)
    print("{}: 서비스 {}개 ({})".format(dst, len(base["services"]),
          ", ".join("{} {}개".format(s["id"], len(s["items"])) for s in base["services"])))
