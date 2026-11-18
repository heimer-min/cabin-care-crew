"""CABIN CARE AI 기내 도우미 — 프롬프트·출력 형식·검증 (docs/DESIGN_V33.md)

API 서버(app.py)와 모델 비교(bench.py)가 함께 쓴다. 파이썬 3.8 표준 라이브러리만 사용(젯슨 기본 환경).

원칙
- AI는 '요청 후보'만 만든다. 실제 요청은 승객이 앱에서 확인 버튼을 눌러야 간다.
- AI가 낸 항목은 서비스 목록(catalog.json, 앱과 같은 목록)과 대조해 없는 항목·잘못된 수량을 버린다.
- 의료·응급은 답하지 않고 승무원 호출을 안내한다(needs_crew).
"""
import json
import os
import time
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
OLLAMA = os.environ.get("OLLAMA_URL", "http://127.0.0.1:11434")

with open(os.path.join(HERE, "catalog.json"), encoding="utf-8") as f:
    CATALOG = json.load(f)

SERVICES = {s["id"]: s for s in CATALOG["services"]}
MEAL_VALUES = {m["value"] for m in CATALOG["meals"]}

# 모델이 반드시 이 모양의 JSON으로 답하게 한다 (Ollama structured outputs)
SCHEMA = {
    "type": "object",
    "properties": {
        "reply": {"type": "string"},
        "items": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "category": {"type": "string", "enum": list(SERVICES)},
                    "item": {"type": "string"},
                    "quantity": {"type": "integer"},
                    "meal": {"type": ["string", "null"]},
                },
                "required": ["category", "item", "quantity"],
            },
        },
        "needs_crew": {"type": "boolean"},
    },
    "required": ["reply", "items", "needs_crew"],
}


def _catalog_text():
    lines = ["[SERVICE LIST] category(label): items — copy item names EXACTLY in Korean"]
    for s in CATALOG["services"]:
        qty = "quantity 1-10" if s["has_qty"] else "inquiry, quantity always 1"
        lines.append("- {} ({}): {} — {}".format(s["id"], s["label"], ", ".join(s["items"]), qty))
    lines.append("")
    lines.append("[MEALS] meal value (copy EXACTLY) / English name / ingredients / allergens")
    for m in CATALOG["meals"]:
        lines.append("- \"{}\" / {} / {} / allergens: {} ({})".format(
            m["value"], m["name_en"], ", ".join(m["ingredients"]), ", ".join(m["allergens"]), ", ".join(m["allergens_en"])))
    return "\n".join(lines)


def ampm(hhmm):
    """'11:25' → '11:25 AM (오전 11:25)' — 24시간제를 모델이 오후로 잘못 읽지 않도록"""
    try:
        h, m = [int(x) for x in str(hhmm).split(":")[:2]]
    except ValueError:
        return str(hhmm)
    h12 = h % 12 or 12
    return "{}:{:02d} {} ({} {}:{:02d})".format(h12, m, "AM" if h < 12 else "PM", "오전" if h < 12 else "오후", h12, m)


LANG_NAME = {"ko": "Korean", "en": "English", "ja": "Japanese", "zh": "Chinese", "fr": "French", "de": "German", "es": "Spanish"}


def detect_lang(text, fallback="en"):
    """메시지 글자로 언어를 정한다 (모델에 맡기면 한국어로 답하는 경우가 많았음)"""
    if any("\uac00" <= c <= "\ud7a3" for c in text):
        return "ko"
    if any("\u3040" <= c <= "\u30ff" for c in text):
        return "ja"
    if any("\u4e00" <= c <= "\u9fff" for c in text):
        return "zh"
    return fallback if fallback in LANG_NAME and fallback not in ("ko", "ja", "zh") else "en"


def system_prompt(flight=None):
    # 항공편 정보가 없으면(티켓 없이 물어봄·남의 예약 번호) 모른다고 분명히 적어 지어내지 않게
    f = "\n[PASSENGER FLIGHT] unknown — never guess flight times, seat or gate; say the passenger can check the ticket screen or ask the crew.\n"
    if flight:
        f = "\n[PASSENGER FLIGHT] {} {} -> {}, departs {}, arrives {}, seat {}\n".format(
            flight["flight_no"], flight["origin"], flight["destination"], ampm(flight["dep"]), ampm(flight["arr"]), flight["seat"])
    return """You are the in-flight assistant of CABIN CARE airline. Read the passenger message and answer ONLY with JSON.

Tasks
1. If the passenger asks for something, put matching entries from the SERVICE LIST into "items".
   - "category" and "item" must be copied exactly from the list (Korean). Never invent items; use the closest "기타 …" item if needed.
     Examples: cola/soda → 탄산음료, water → 생수, orange juice → 주스, green/black tea → 차, quilt → 담요.
   - Alcohol is not served: do not add items, suggest a non-alcoholic drink instead.
   - If no number is given, quantity is 1. Drinks/comfort items 1-10, inquiries always 1.
   - For meal inquiries put the meal value into "meal" (null if unknown).
2. If it is a question, leave "items" empty and answer briefly in "reply" using ONLY the lists and flight info below.
   If unsure, say to check with the crew. For allergy questions, check each meal's allergens carefully,
   name only meals that do NOT contain the allergen, and add that the crew should confirm.
3. If it is a medical emergency (pain, injury, breathing trouble, fainting…), set "needs_crew" true, leave "items" empty,
   and in "reply" only tell them to press the crew call button at their seat now. No diagnosis or advice.
4. "reply": 1-2 polite sentences in the REPLY LANGUAGE given with the message. For requests, ask for confirmation
   (e.g. "Shall I request the following?").

""" + _catalog_text() + f


def validate(raw):
    """모델 출력(JSON 문자열)을 검사해 안전한 결과만 돌려준다."""
    try:
        data = json.loads(raw)
    except ValueError:
        return {"reply": "", "items": [], "needs_crew": False, "error": "BAD_JSON"}
    items, dropped = [], []
    for it in data.get("items") or []:
        cat = SERVICES.get(str(it.get("category")))
        name = str(it.get("item", "")).strip()
        if not cat or name not in cat["items"]:
            dropped.append(it)
            continue
        try:
            q = int(it.get("quantity") or 1)
        except (TypeError, ValueError):
            q = 1
        q = max(1, min(10, q)) if cat["has_qty"] else 1
        meal = it.get("meal")
        meal = meal if (cat["id"] == "meal" and meal in MEAL_VALUES) else None
        # 같은 항목은 합친다
        same = next((x for x in items if x["category"] == cat["id"] and x["item"] == name and x["meal"] == meal), None)
        if same:
            same["quantity"] = min(10, same["quantity"] + q) if cat["has_qty"] else 1
        else:
            items.append({"category": cat["id"], "category_label": cat["label"], "item": name, "quantity": q, "meal": meal})
    needs_crew = bool(data.get("needs_crew"))
    if needs_crew:
        items = []
    return {"reply": str(data.get("reply", ""))[:600], "items": items[:10], "needs_crew": needs_crew, "dropped": dropped}


def ask(message, model, flight=None, lang=None, timeout=120):
    reply_lang = LANG_NAME[detect_lang(message, lang or "en")]
    """Ollama에 물어보고 검증된 결과 + 시간 정보를 돌려준다."""
    body = {
        "model": model,
        "stream": False,
        "format": SCHEMA,
        "options": {"temperature": 0.1, "num_ctx": 4096},
        "keep_alive": "24h",  # 하루 동안 GPU 메모리에 유지 → 첫 응답이 느리지 않게
        "messages": [
            {"role": "system", "content": system_prompt(flight)},
            {"role": "user", "content": "REPLY LANGUAGE: {}\nPASSENGER MESSAGE: {}".format(reply_lang, message[:500])},
        ],
    }
    req = urllib.request.Request(OLLAMA + "/api/chat", data=json.dumps(body).encode(), headers={"Content-Type": "application/json"})
    t0 = time.time()
    with urllib.request.urlopen(req, timeout=timeout) as r:
        res = json.load(r)
    out = validate(res.get("message", {}).get("content", ""))
    ev, ed = res.get("eval_count", 0), res.get("eval_duration", 1)
    out["timing"] = {"seconds": round(time.time() - t0, 2), "tokens_per_sec": round(ev / (ed / 1e9), 1) if ed else None}
    return out
