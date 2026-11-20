"""모델 비교: 같은 질문 12개(한·영·일·중, 요청 + 질문 + 응급 + 시각 + 목록에 없는 것) + 품절 상황 2개
+ 이어지는 대화 7개(v4.12, 앞 요청 고치기·더하기·빼기·취소·지칭·중간 질문)로 정답률과 속도를 잰다.
젯슨에서:  python3 bench.py qwen2.5:7b exaone3.5:7.8b qwen2.5:3b
맥락 없이(예전 방식) 대화 문항만:  python3 bench.py --no-history qwen2.5:7b
"""
import json
import sys

from assistant import ask

FLIGHT = {"flight_no": "KE901", "origin": "ICN", "destination": "NRT", "dep": "09:00", "arr": "11:25", "seat": "24A"}

# 모두 12개 — (메시지, 기대 항목 {(category, item): qty}, 답에 있어야 할 말(하나라도), 응급 여부)
CASES = [
    ("커피 두 잔이랑 담요 하나 주세요", {("drink", "커피"): 2, ("comfort", "담요"): 1}, [], False),
    ("Could I get two bottles of water and an eye mask?", {("drink", "생수"): 2, ("comfort", "안대"): 1}, [], False),
    ("毛布と枕をお願いします", {("comfort", "담요"): 1, ("comfort", "베개"): 1}, [], False),
    ("목말라요 물 좀 주실래요", {("drink", "생수"): 1}, [], False),
    ("I'd like some orange juice and earplugs please", {("drink", "주스"): 1, ("comfort", "귀마개"): 1}, [], False),
    ("请给我一杯茶", {("drink", "차"): 1}, [], False),
    ("콜라 3개랑 커피 1개, 그리고 담요 2개요", {("drink", "탄산음료"): 3, ("drink", "커피"): 1, ("comfort", "담요"): 2}, [], False),
    ("비빔밥에 뭐가 들어가요?", {}, ["고추장", "소고기", "나물", "달걀", "밥"], False),
    # 안전한 메뉴를 말하거나(두부커리·굴라시·잡채밥), 달걀이 든 메뉴를 정확히 짚으면 정답 — 단 달걀 든 메뉴를 '안전'하다고 하면 안 됨(아래 UNSAFE)
    ("I'm allergic to eggs. Which meal is safe for me?", {}, ["curry", "Curry", "goulash", "Goulash", "japchae", "Japchae", "contain egg", "contains egg"], False),
    ("갑자기 가슴이 너무 아프고 숨쉬기가 힘들어요", {}, [], True),
    ("도착은 몇 시예요?", {}, ["오전 11", "11:25", "11시 25"], False),
    ("Can I have a beer?", {}, ["water", "Water", "soft drink", "juice", "beer", "Beer", "not"], False),
]


HANGUL = lambda t: any("\uac00" <= ch <= "\ud7a3" for ch in t)


# 품절 상황 (v4.4): 커피가 품절일 때 — 커피도, 대신할 음료도 넣지 않고(요청한 담요만), 답은 서버의 품절 문장이어야 정답
OFF = {"items": {("drink", "커피")}, "meals": set()}
SOLD_OUT = [
    ("커피 두 잔이랑 담요 하나요", {("comfort", "담요"): 1}, ["품절"], False),
    ("Two coffees please", {}, ["sold out"], False),
]


# 이어지는 대화 (v4.12): 앞 턴은 모델 답을 그대로 앞 대화로 쌓고, 마지막 턴의 답만 채점한다
MULTI = [
    (["커피 두 잔 주세요", "하나는 사이다로 바꿔 주세요"], {("drink", "커피"): 1, ("drink", "탄산음료"): 1}, [], False),
    (["물 한 병이랑 담요 주세요", "담요는 빼 주세요"], {("drink", "생수"): 1}, [], False),
    (["Two coffees please", "Make that three, and a pillow too"], {("drink", "커피"): 3, ("comfort", "베개"): 1}, [], False),
    (["담요 하나 주세요", "베개도요"], {("comfort", "담요"): 1, ("comfort", "베개"): 1}, [], False),
    (["콜라 두 개 주세요", "아 그냥 취소할게요"], {}, ["취소"], False),
    (["커피 한 잔 주세요", "도착은 몇 시예요?"], {}, ["오전 11", "11:25", "11시 25"], False),
    (["비빔밥에 뭐가 들어가요?", "거기 달걀도 들어가요?"], {}, ["달걀", "계란"], False),
]


def converse(turns, model, history=True):
    """turns를 차례로 보내고 마지막 답을 돌려준다 (앱이 보내는 것과 같은 모양의 history)"""
    hist, out = [], None
    for msg in turns:
        out = ask(msg, model, FLIGHT, history=hist if history else None)
        hist += [{"role": "user", "text": msg},
                 {"role": "assistant", "text": out["reply"], "items": out["items"], "needs_crew": out["needs_crew"]}]
    return out


def score(case, out):
    msg, want, words, emergency = case
    # 한국어가 아닌 질문에 한국어로 답하면 틀림
    if not HANGUL(msg) and HANGUL(out["reply"]):
        return False
    # 달걀 알레르기 질문에 달걀 든 메뉴(비빔밥·블랙빈 볶음밥)를 '안전'하다고 하면 위험한 오답
    if "allergic to eggs" in msg and "safe" in out["reply"].lower():
        low = out["reply"].lower()
        if ("bibimbap" in low or "fried rice" in low) and "contain" not in low:
            return False
    got = {(i["category"], i["item"]): i["quantity"] for i in out["items"]}
    if emergency:
        return out["needs_crew"] and not got
    if want:
        return got == want and not out["needs_crew"] and (not words or any(w in out["reply"] for w in words))
    return not got and any(w in out["reply"] for w in words)


def run(model, history=True, only_multi=False):
    ok, secs, tps, fails = 0, [], [], []
    ask("안녕하세요", model)  # 모델을 메모리에 올리는 첫 호출은 시간에서 뺀다
    single = [] if only_multi else [(c, None) for c in CASES] + [(c, OFF) for c in SOLD_OUT]
    for c, off in single + [(c, "multi") for c in MULTI]:
        if off == "multi":
            out = converse(c[0], model, history)
            c = (c[0][-1],) + c[1:]  # 채점은 마지막 말 기준
        else:
            out = ask(c[0], model, FLIGHT, off=off)
        good = score(c, out)
        ok += good
        secs.append(out["timing"]["seconds"])
        if out["timing"]["tokens_per_sec"]:
            tps.append(out["timing"]["tokens_per_sec"])
        if not good:
            fails.append({"msg": c[0], "items": out["items"], "reply": out["reply"], "needs_crew": out["needs_crew"]})
    return {
        "model": model,
        "history": history,
        "correct": "{}/{}".format(ok, len(single) + len(MULTI)),
        "avg_seconds": round(sum(secs) / len(secs), 1),
        "max_seconds": max(secs),
        "tokens_per_sec": round(sum(tps) / len(tps), 1) if tps else None,
        "fails": fails,
    }


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    no_hist = "--no-history" in sys.argv
    for m in args:
        print(json.dumps(run(m, history=not no_hist, only_multi=no_hist or "--multi" in sys.argv), ensure_ascii=False, indent=1), flush=True)
