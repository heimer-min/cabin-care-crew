"""장소·길찾기·날씨 서버 답 기록 — 고치기 전후 비교용 (v4.14, 모델 없이 외부 API만)

젯슨에서:  CATALOG_FILE=catalog_demo.json python3 compare_places.py 기록.json
           python3 compare_places.py --diff 전.json 후.json
KEEP(인천–파리·한국)은 고친 뒤에도 같아야 하고, NEW(다른 나라)는 그 나라 장소가 나와야 한다.
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

FLIGHT = {"flight_no": "KE901", "origin": "ICN", "destination": "CDG", "dep": "12:05", "arr": "18:35", "seat": "30C"}
KEEP = [
    "에펠탑 근처 맛집 추천해 줘", "파리 관광지 추천해 줘", "루브르 근처 카페 알려 줘", "몽마르트 맛집", "파리 맛집 추천",
    "맛집 추천해 줘", "Recommend a restaurant near the Eiffel Tower", "Things to do in Paris", "샹젤리제 근처 쇼핑",
    "명동 카페 추천", "강남역 맛집", "연세대학교 근처 맛집 추천해 줘", "목포 맛집", "성수동 카페", "부산 해운대 맛집",
    "에펠탑에서 루브르까지 어떻게 가요?", "공항에서 시내 가는 법 알려 줘", "강남역에서 명동까지 어떻게 가요?",
    "파리 지금 날씨 어때요?", "뮌헨 날씨 알려 줘",
]
NEW = [
    "홍콩 맛집 추천", "홍콩 여행지 추천해 줘", "방콕 관광지 추천해 줘", "타이베이 야시장 추천", "싱가포르 맛집 추천",
    "바르셀로나 맛집", "뉴욕 가 볼 만한 곳", "도쿄 시부야 카페 추천", "다낭 해변 근처 맛집", "Things to do in Hong Kong",
]


def run(path):
    import general
    out = {}
    for q in KEEP + NEW:
        used, src, pa = [], [], []
        ko = any("가" <= c <= "힣" for c in q)
        general.server_data(q, FLIGHT, lambda e: None, used, src, "ko" if ko else "en", pa)
        out[q] = {"tools": used, "answer": pa[0] if pa else None, "links": [s["title"] for s in src][:5]}
        print(("KEEP " if q in KEEP else "NEW  ") + q + " → " + ((pa[0] if pa else "(모델에게 맡김)")[:150].replace("\n", " / ")))
    json.dump(out, open(path, "w"), ensure_ascii=False, indent=1)


def diff(a, b):
    a, b = json.load(open(a)), json.load(open(b))
    same = 0
    for q in KEEP:
        x, y = a.get(q) or {}, b.get(q) or {}
        # Google은 같은 질문에도 순서가 조금씩 바뀐다 → 쓴 도구 + 장소 묶음 + 첫 줄(어디서 찾았는지)로 비교
        key = lambda r: (r.get("tools"), sorted(r.get("links") or []), (r.get("answer") or "").split("\n")[0])
        if key(x) == key(y):
            same += 1
        else:
            print("❗ 바뀜:", q, "\n   전:", (x or {}).get("tools"), (x or {}).get("links"), "\n   후:", (y or {}).get("tools"), (y or {}).get("links"))
    print("인천–파리·한국 {}/{} 같음".format(same, len(KEEP)))


if __name__ == "__main__":
    if sys.argv[1] == "--diff":
        diff(sys.argv[2], sys.argv[3])
    else:
        run(sys.argv[1])
