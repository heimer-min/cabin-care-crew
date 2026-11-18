"""AI 출력 검증만 시험 (모델·네트워크 없이): python3 ai-server/test_assistant.py"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import assistant  # noqa: E402

OFF = {"items": {("drink", "커피")}, "meals": {"첫 번째 식사 · 비빔밥"}}
fails = 0


def check(name, ok, detail=""):
    global fails
    print(("✅ " if ok else "❌ ") + name + ("" if ok else "  → " + str(detail)))
    if not ok:
        fails += 1


raw = json.dumps({"reply": "요청할까요?", "needs_crew": False, "items": [
    {"category": "drink", "item": "커피", "quantity": 2},
    {"category": "comfort", "item": "담요", "quantity": 1},
    {"category": "meal", "item": "알레르기 문의", "quantity": 1, "meal": "첫 번째 식사 · 비빔밥"},
]})
out = assistant.validate(raw, OFF)
check("품절 항목(커피)은 빠짐", [i["item"] for i in out["items"]] == ["담요", "알레르기 문의"], out["items"])
check("제공 안 하는 메뉴 문의는 메뉴만 비움", out["items"][1]["meal"] is None, out["items"])
check("뺀 것은 unavailable 로", out["unavailable"] == ["커피", "첫 번째 식사 · 비빔밥"], out["unavailable"])
out2 = assistant.validate(raw)
check("품절이 없으면 그대로", len(out2["items"]) == 3 and out2["unavailable"] == [], out2)
check("일부를 뺐으면 답 문장은 서버 문장(나머지 요청)", out["reply"] == assistant.SOLD_OUT_REPLY["ko"][0], out["reply"])
only = json.dumps({"reply": "Shall I request two coffees?", "needs_crew": False, "items": [{"category": "drink", "item": "커피", "quantity": 2}]})
out3 = assistant.validate(only, OFF, "en")
check("모두 품절이면 '품절입니다' 문장, 항목 없음", out3["items"] == [] and out3["reply"] == assistant.SOLD_OUT_REPLY["en"][1], out3)
check("모델에게는 품절을 알리지 않음(대신 넣기 방지)", "NOT AVAILABLE" not in assistant.system_prompt(None))
check("7개 언어 문장", set(assistant.SOLD_OUT_REPLY) == set(assistant.LANG_NAME))
print("\n모두 통과" if not fails else "\n실패 {}건".format(fails))
sys.exit(1 if fails else 0)
