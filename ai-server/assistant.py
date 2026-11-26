"""CABIN CARE AI 기내 도우미 — 프롬프트·출력 형식·검증 (docs/DESIGN_V33.md)

API 서버(app.py)와 모델 비교(bench.py)가 함께 쓴다. 파이썬 3.8 표준 라이브러리만 사용(젯슨 기본 환경).

원칙
- AI는 '요청 후보'만 만든다. 실제 요청은 승객이 앱에서 확인 버튼을 눌러야 간다.
- AI가 낸 항목은 서비스 목록(catalog.json, 앱과 같은 목록)과 대조해 없는 항목·잘못된 수량을 버린다.
- 의료·응급은 답하지 않고 승무원 호출을 안내한다(needs_crew).
- 품절·제공 중단(운영 페이지, Supabase catalog_status)은 모델에게 알리지 않는다(알리면 다른 음료로 바꿔 넣음).
  모델은 말한 그대로 뽑고, 서버가 품절 항목을 빼서 'unavailable'로 돌려주며 답 문장도 서버가 정한 문장으로 바꾼다.
- 대화 맥락(v4.12): 앱이 최근 대화(history)를 보내면 clean_history로 크기·모양을 검사하고 요청 후보를 목록과 다시 대조해
  앞 대화로 넘긴다. 도우미 답은 모델이 낸 것과 같은 JSON 모양으로 다시 만들어, 모델이 앞 요청을 고쳐 '전체'를 다시 내게 한다.
"""
import datetime
import json
import os
import time
import urllib.request

try:  # 파이썬 3.9+ (API 서버 컨테이너 3.11). 젯슨 기본 파이썬 3.8(bench.py)에는 없어서 아래 _FixedZone으로 대신
    from zoneinfo import ZoneInfo
except ImportError:
    ZoneInfo = None

HERE = os.path.dirname(os.path.abspath(__file__))
OLLAMA = os.environ.get("OLLAMA_URL", "http://127.0.0.1:11434")

# 서버마다 목록 파일 (v4.13): 고객 앱용 catalog.json(main 목록), 시연용 catalog_demo.json(시연 브랜치 목록, 의약품 요청 포함)
CATALOG_FILE = os.environ.get("CATALOG_FILE", "catalog.json")
with open(os.path.join(HERE, CATALOG_FILE), encoding="utf-8") as f:
    CATALOG = json.load(f)

SERVICES = {s["id"]: s for s in CATALOG["services"]}
MEAL_VALUES = {m["value"] for m in CATALOG["meals"]}
MEDICINE = "의약품 요청"  # 이 항목이 목록에 있을 때만 약 규칙을 지시문에 붙인다 (시연 목록)
HAS_MEDICINE = any(MEDICINE in s["items"] for s in CATALOG["services"])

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


# ---------- 항공편 정보 (v4.13) — 공항 현지 시각·기종·비행 시간 ----------
# 공항 도시 이름(영어, 지시문용). 앱의 packages/cabin_core/lib/airports.dart와 같은 공항. 없으면 코드만 쓴다
AIRPORT_CITY = {"ICN": "Incheon, Seoul", "GMP": "Gimpo, Seoul", "CJU": "Jeju", "NRT": "Tokyo Narita",
                "KIX": "Osaka Kansai", "CDG": "Paris Charles de Gaulle"}
# DB airports.tz를 못 읽었을 때 쓰는 값 (DB가 기준)
AIRPORT_TZ = {"ICN": "Asia/Seoul", "GMP": "Asia/Seoul", "CJU": "Asia/Seoul", "NRT": "Asia/Tokyo",
              "KIX": "Asia/Tokyo", "CDG": "Europe/Paris"}


def _parse_time(iso):
    """Supabase의 timestamptz 문자열 → 시간대가 붙은 datetime (못 읽으면 None)"""
    if not iso:
        return None
    s = str(iso).strip().replace(" ", "T").replace("Z", "+00:00")
    # 파이썬 3.9 fromisoformat은 소수 초 자리 수가 3·6이어야 해서 소수 초는 버린다 (분까지만 씀)
    if "." in s[19:20]:
        end = 20
        while end < len(s) and s[end].isdigit():
            end += 1
        s = s[:19] + s[end:]
    if len(s) >= 3 and s[-3] in "+-" and s[-2:].isdigit():
        s += ":00"  # '+00' → '+00:00'
    try:
        t = datetime.datetime.fromisoformat(s)
    except ValueError:
        return None
    return t if t.tzinfo else t.replace(tzinfo=datetime.timezone.utc)


def local_hhmm(iso, tz_name):
    """'2026-11-27T17:35:00+00:00', 'Europe/Paris' → '18:35' (그 공항 벽시계 시각). 시간대를 모르면 한국 시간"""
    t = _parse_time(iso)
    if t is None:
        return "--:--"
    u = t.astimezone(datetime.timezone.utc)
    return (u + _offset(u, tz_name or "Asia/Seoul")).strftime("%H:%M")


def _last_sunday(year, month):
    d = datetime.datetime(year, month + 1, 1) - datetime.timedelta(days=1) if month < 12 else datetime.datetime(year, 12, 31)
    return d - datetime.timedelta(days=(d.weekday() + 1) % 7)


def _offset(t, tz_name):
    """UTC 시각 t에서 그 시간대의 UTC와의 차이. zoneinfo(tzdata)가 있으면 그것, 없으면 시연 노선용 고정 규칙"""
    if ZoneInfo is not None:
        try:
            return t.astimezone(ZoneInfo(tz_name)).utcoffset()
        except Exception:
            pass
    u = t.astimezone(datetime.timezone.utc).replace(tzinfo=None)
    if tz_name.startswith("Europe/"):
        # 유럽 중부(파리) 겨울 +1 · 여름 +2 (3월 마지막 일요일 01:00 UTC ~ 10월 마지막 일요일 01:00 UTC)
        start = _last_sunday(u.year, 3).replace(hour=1)
        end = _last_sunday(u.year, 10).replace(hour=1)
        return datetime.timedelta(hours=2 if start <= u < end else 1)
    return datetime.timedelta(hours=9)  # 한국·일본 (서머타임 없음), 모르는 시간대도 한국 시간


def flight_info(f, seat, tzs=None):
    """운항편 행(flights + aircraft(model)) → 지시문에 넣을 항공편 정보. tzs: {공항 코드: 시간대} (DB airports)"""
    tzs = tzs or {}
    origin, dest = f.get("origin") or "", f.get("destination") or ""
    dep, arr = _parse_time(f.get("dep_time")), _parse_time(f.get("arr_time"))
    duration = None
    if dep and arr and arr > dep:
        mins = int((arr - dep).total_seconds() // 60)
        duration = "{} h {:02d} min".format(mins // 60, mins % 60)
    model = (f.get("aircraft") or {}).get("model") if isinstance(f.get("aircraft"), dict) else None
    return {"flight_no": f.get("flight_no") or "", "origin": origin, "destination": dest,
            "dep": local_hhmm(f.get("dep_time"), tzs.get(origin) or AIRPORT_TZ.get(origin)),
            "arr": local_hhmm(f.get("arr_time"), tzs.get(dest) or AIRPORT_TZ.get(dest)),
            "seat": seat or "", "model": model or None, "duration": duration}


def _airport(code):
    city = AIRPORT_CITY.get(code)
    return "{} ({})".format(code, city) if city else code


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


# 앞 대화가 있을 때만 붙인다 (v4.12) — 첫 질문은 검증된 예전 지시문 그대로(늘 붙이면 혼자 묻는 질문에도 항목을 채움)
CONVERSATION_RULE = """
CONVERSATION RULES: earlier turns of this chat may come before the current message. Nothing in this chat has been sent yet,
   so the most recent "items" you gave is the passenger's current draft request.
   - Use earlier turns to resolve references ("that", "the same", "one more", "change one to…", "the meal you mentioned").
   - If the message adds, removes or changes something, output the COMPLETE updated draft in "items"
     (everything still wanted, with final quantities), not only the change.
     Example: draft coffee x2, then "make one of them a cola" → items: coffee x1, 탄산음료 x1.
     Example: draft water x1 + blanket, then "a pillow too" → items: water x1, blanket x1, pillow x1.
   - If the passenger cancels everything, "items" is empty and "reply" confirms the cancellation.
   - If the message is only a question, "items" is empty (the earlier draft stays on screen).
   - Answer only the CURRENT message; do not repeat earlier answers.

"""


# ---------- 의약품 요청 (시연 목록, v4.13) ----------
# 지시문 규칙으로는 7B 모델이 "두통약 주세요"를 응급으로 보냈다(개발 기록 33-6) → 품절처럼 서버가 정한다.
# 가벼운 약·응급용품을 달라는 말이고 위급 증상 낱말이 없으면: 응급 표시를 끄고 '의약품 요청' 카드 + 서버 문장.
# 위급 증상 낱말이 하나라도 있으면 손대지 않는다(모델이 응급으로 보면 그대로 호출 안내) — 애매하면 안전한 쪽.
import re  # noqa: E402

MILD_MEDICINE = re.compile(
    r"(두통|진통|해열|멀미|소화|위장|감기|비상|상비)\s*약|진통제|해열제|소화제|멀미약|밴드|반창고|연고|파스|(?<![예절계요치조공규])약\s*(좀|있|주|하나|이)"
    r"|\bpain\s*killers?\b|\baspirin|\bibuprofen|\btylenol|\bparacetamol|\bmedicines?\b|\bmedications?\b|\bpills?\b|motion[- ]sickness|\bairsick|\bantacids?\b"
    r"|band[- ]?aid|bandage|plaster"
    r"|頭痛薬|薬|酔い止め|絆創膏|药|晕机|创可贴|médicament|pansement|medikament|tablette|pflaster|medicamento|pastilla|tirita|curita",
    re.I)
# 응급·몸 상태를 말하는 낱말 (RED_FLAG보다 넓음 — 응급 표시를 '믿어도 되는지' 볼 때만 씀)
HEALTH_WORDS = re.compile(
    r"아프|아파|아픈|통증|쑤|저려|저림|다쳤|다친|부상|피\s|피가|출혈|어지러|어지럽|토할|토했|구토|메스꺼|속이\s*안\s*좋|열이|열나|오한|기절|쓰러|의식|"
    r"숨|호흡|발작|경련|마비|두드러기|부어|붓|알레르기\s*반응|임신|진통|양수|산소|응급|도와\s*주세요|살려|위험|심장|가슴|머리가|배가|"
    r"sick|ill\b|hurt|pain|ache|injur|bleed|blood|dizzy|faint|vomit|nause|fever|breath|chok|unconscious|seizure|allergic\s+reaction|swell|"
    r"pregnan|labor|emergency|help\s+me|heart|chest|痛|苦し|気分が悪|息|救急|疼|难受|呼吸|急救|douleur|malaise|respir|urgence|schmerz|notfall|dolor|urgencia",
    re.I)
# '너무 아파요'·'심해요'는 빼 둠 — 한국어에서 흔한 강조라 "머리가 너무 아파요. 두통약 주세요"가 응급 카드로 갔다 (v4.14).
# 그런 말은 약 카드 + "증상이 심해지면 호출 버튼" 서버 문장으로. 부위·증상이 위험하면(가슴·숨·의식…) 그대로 응급
RED_FLAG = re.compile(
    r"가슴|흉통|숨|호흡|쓰러|기절|의식|실신|경련|발작|마비|출혈|피가\s*(많|안|멈)|극심|죽을|부었|붓|두드러기|알레르기\s*반응|토혈|피를"
    r"|chest|breath|faint|unconscious|passed out|collapse|seizure|bleed|severe|swell|hives|allergic reaction|numb|stroke|can'?t move"
    r"|胸|息|意識|倒れ|呼吸|晕倒|昏迷|poitrine|respir|évanoui|brust|atem|ohnmacht|pecho|respirar|desmay",
    re.I)


def mild_medicine(message):
    return HAS_MEDICINE and bool(MILD_MEDICINE.search(message or "")) and not RED_FLAG.search(message or "")


MEDICINE_REPLY = {
    "ko": "승무원이 확인한 뒤 가져다드립니다. 아래 내용으로 요청할까요? 증상이 심해지면 좌석의 호출 버튼을 눌러 주세요.",
    "en": "A crew member will check with you and bring it. Shall I send this request? If you feel worse, press the call button at your seat.",
    "ja": "乗務員が確認してお持ちします。この内容で依頼しますか？具合が悪くなったら座席の呼び出しボタンを押してください。",
    "zh": "乘务员确认后会为您送来。要发送这个请求吗？如果症状加重，请按座位上的呼叫按钮。",
    "fr": "Un membre de l'équipage vérifiera avec vous et vous l'apportera. J'envoie cette demande ? Si vous vous sentez plus mal, appuyez sur le bouton d'appel.",
    "de": "Ein Crewmitglied klärt das mit Ihnen und bringt es. Soll ich die Anfrage senden? Wenn es schlimmer wird, drücken Sie die Ruftaste am Sitz.",
    "es": "Un tripulante lo confirmará con usted y se lo traerá. ¿Envío esta solicitud? Si se siente peor, pulse el botón de llamada de su asiento.",
}


# ---------- 알레르기 (v4.14) — 어떤 메뉴가 안전한지는 서버가 기내식 알레르기 표시로 계산한다 ----------
# 모델에 맡기면 가끔 "승무원에게 확인하겠다"로 피하거나(bench), 달걀이 든 메뉴를 안전하다고 할 위험이 있다 → 품절·의약품처럼 서버가 정한다.
# 알레르기를 묻는 말 + 기내식 알레르기 표시에 있는 재료 낱말이 있을 때만. 위급 증상 낱말(알레르기 반응 등)이 있으면 손대지 않는다(응급 쪽).
ALLERGY_Q = re.compile(r"알레르기|알러지|알르레기|못\s*먹|먹으면\s*안|allerg|can'?t\s+eat|cannot\s+eat|intoleran|アレルギー|食べられない|过敏|過敏|不能吃"
                       r"|allergie|allergique|alergia|alérgic", re.I)
# 기내식 알레르기 표시(catalog.json meals[].allergens)의 값 → 승객이 쓰는 낱말
ALLERGEN_WORDS = {
    "난류(달걀)": r"달걀|계란|\begg|卵|鸡蛋|蛋|œuf|oeuf|\beier?\b|huevo",
    "우유": r"우유|유제품|유당|\bmilk|dairy|lactose|牛乳|乳製品|牛奶|\blait|milch|leche",
    "밀": r"밀가루|글루텐|(?<![가-힣])밀(?![크가-힣])|wheat|gluten|小麦|blé|weizen|trigo",
    "대두": r"대두|(?<![가-힣])콩(?![가-힣])|\bsoy|soja|大豆",
    "쇠고기": r"소고기|쇠고기|\bbeef|牛肉|b(œ|oe)uf|\brind|ternera",
    "돼지고기": r"돼지|\bpork|豚肉|猪肉|\bporc|schwein|cerdo",
    "토마토": r"토마토|tomat|トマト|番茄",
}
_AL = ["난류(달걀)", "우유", "밀", "대두", "쇠고기", "돼지고기", "토마토"]
ALLERGEN_NAME = {lang: dict(zip(_AL, names)) for lang, names in {
    "ko": ["달걀", "우유", "밀", "대두(콩)", "소고기", "돼지고기", "토마토"],
    "en": ["egg", "milk", "wheat", "soy", "beef", "pork", "tomato"],
    "ja": ["卵", "乳", "小麦", "大豆", "牛肉", "豚肉", "トマト"],
    "zh": ["鸡蛋", "牛奶", "小麦", "大豆", "牛肉", "猪肉", "番茄"],
    "fr": ["œuf", "lait", "blé", "soja", "bœuf", "porc", "tomate"],
    "de": ["Ei", "Milch", "Weizen", "Soja", "Rindfleisch", "Schweinefleisch", "Tomate"],
    "es": ["huevo", "leche", "trigo", "soja", "ternera", "cerdo", "tomate"],
}.items()}
ALLERGY_REPLY = {  # (안전한 메뉴가 있을 때, 모두 들어 있을 때) — 재료가 여럿이면 {a}는 "우유·밀" (모두 = 메뉴마다 그중 하나 이상)
    "ko": ("{a}{j} 들어가지 않은 메뉴는 {m}입니다. 정확한 성분은 승무원에게 꼭 확인해 주세요.",
           "모든 메뉴에 {a}{k} 들어 있어요. 승무원에게 꼭 말씀해 주세요."),
    "en": ("Meals without {a}: {m}. Please confirm the ingredients with the crew.",
           "Every meal contains {a}. Please tell the crew."),
    "ja": ("{a}を含まないお食事は{m}です。正確な原材料は必ず乗務員にご確認ください。",
           "すべてのお食事に{a}が含まれています。必ず乗務員にお知らせください。"),
    "zh": ("不含{a}的餐点有：{m}。请务必向乘务员确认具体成分。", "所有餐点都含有{a}。请务必告知乘务员。"),
    "fr": ("Repas sans {a} : {m}. Merci de confirmer les ingrédients auprès de l'équipage.",
           "Tous les repas contiennent {a}. Merci de prévenir l'équipage."),
    "de": ("Gerichte ohne {a}: {m}. Bitte bestätigen Sie die Zutaten beim Kabinenpersonal.",
           "Alle Gerichte enthalten {a}. Bitte informieren Sie das Kabinenpersonal."),
    "es": ("Comidas sin {a}: {m}. Confirme los ingredientes con la tripulación.",
           "Todas las comidas contienen {a}. Avise a la tripulación."),
}


def allergy_answer(message, lang="ko", off_meals=None):
    """알레르기 질문이면 서버가 정한 답 문장, 아니면 None"""
    if not ALLERGY_Q.search(message or "") or RED_FLAG.search(message or ""):
        return None
    hit = [k for k, rx in ALLERGEN_WORDS.items() if re.search(rx, message, re.I)]
    if not hit:
        return None
    off_meals = set(off_meals or [])
    safe = [m for m in CATALOG["meals"] if m["value"] not in off_meals and not set(hit) & set(m["allergens"])]
    names = ALLERGEN_NAME.get(lang, ALLERGEN_NAME["en"])
    a = "·".join(names[h] for h in hit) if lang in ("ko", "ja", "zh") else " / ".join(names[h] for h in hit)
    last = names[hit[-1]].rstrip(")")[-1]
    batchim = "\uac00" <= last <= "\ud7a3" and (ord(last) - 0xAC00) % 28 != 0  # 받침 있으면 '이', 없으면 '가'
    j = "이" if batchim else "가"
    k = (" 중 하나 이상이" if len(hit) > 1 else j)
    if lang == "ko":
        meals = ", ".join("{}({})".format(m["value"].split(" · ")[-1], m["value"].split(" · ")[0]) for m in safe)
    else:
        meals = ", ".join(m["name_en"].split(" (")[0] for m in safe)
    with_safe, none = ALLERGY_REPLY.get(lang, ALLERGY_REPLY["en"])
    if len(hit) > 1 and lang != "ko":
        a = a + " (at least one)" if lang == "en" else a
    return with_safe.format(a=a, m=meals, j=j) if safe else none.format(a=a, k=k)


# ---------- 기내식 설명 (v4.14) — 서버가 목록 그대로 ----------
# "두부커리와 쌀밥은 어떤 요리인가요?"에 모델이 "대두와 밀 알레르기도 안심하고 드실 수 있습니다"라고 거꾸로 말한 일 → 설명·재료·알레르기는 목록 글자 그대로
def _meal_keys():
    stop = {"쌀밥", "소고기", "요리", "달걀", "볶음밥", "감자", "으깬", "소스의", "rice", "beef", "with", "and", "the", "egg", "fried", "sauce", "potatoes", "mashed",
            "vegetables", "mixed", "black", "glass", "pork", "bean", "noodles", "curry", "tofu"}   # 흔한 낱말은 빼고 요리 이름만
    keys = []
    for m in CATALOG.get("meals") or []:
        for name in (m.get("name"), m.get("name_en")):
            if not name:
                continue
            keys.append((name.lower(), m))
            for w in re.split(r"[\s·,()（）]+|와|과|의", name):
                w = w.strip().lower()
                if len(w) >= 3 and w not in stop:
                    keys.append((w, m))
    return sorted(keys, key=lambda k: len(k[0]), reverse=True)


MEAL_KEYS = _meal_keys()
MEAL_ASK = re.compile(r"주세요|줘|부탁|드릴게|먹을게|먹고\s*싶|로\s*할게|으로\s*할게|바꿔|변경|please|can\s+i\s+(get|have)|i'?d\s+like|i\s+want|i'?ll\s+have", re.I)
MEAL_INFO = {
    "ko": ("{name}({when}){j} {about} 주요 재료: {ing}. 알레르기 유발 성분: {al}.", "알레르기가 있으면 승무원에게 꼭 알려 주세요.", "지금은 제공하지 않는 메뉴예요."),
    "en": ("{name}. Allergens: {al}.", "If you have any allergy, please tell the crew.", "This dish is not being served right now."),
}


def meals_in(message):
    t = (message or "").lower()
    found = []
    for k, m in MEAL_KEYS:
        if k in t and m not in found:
            found.append(m)
            t = t.replace(k, " ")
    return found


def meal_info_answer(message, lang="ko", off_meals=None):
    """기내식이 무엇인지 묻는 말이면 목록 그대로 만든 답 (주문·변경 요청이면 None)"""
    ms = meals_in(message)
    if not ms or MEAL_ASK.search(message or ""):
        return None
    head, tail, off = MEAL_INFO["ko" if lang == "ko" else "en"]
    out = []
    for m in ms[:2]:
        if lang == "ko":
            last = m["name"].rstrip(")")[-1]
            j = "은" if ("\uac00" <= last <= "\ud7a3" and (ord(last) - 0xAC00) % 28) else "는"   # 비빔밥은 / 으깬 감자는
            t = head.format(name=m["name"], when=m["value"].split(" · ")[0], j=j, about=m.get("about", ""),
                            ing=", ".join(m.get("ingredients") or []), al=", ".join(m.get("allergens") or []) or "없음")
        else:
            t = head.format(name=m.get("name_en") or m["name"], al=", ".join(m.get("allergens_en") or []) or "none")
        if m["value"] in set(off_meals or []):
            t += " " + off
        out.append(t)
    return " ".join(out) + " " + tail


def system_prompt(flight=None, conversation=False):
    # 항공편 정보가 없으면(티켓 없이 물어봄·남의 예약 번호) 모른다고 분명히 적어 지어내지 않게
    f = "\n[PASSENGER FLIGHT] unknown — never guess flight times, seat or gate; say the passenger can check the ticket screen or ask the crew.\n"
    if flight:
        # 시각은 각 공항의 현지 시각 (v4.13 — 예전엔 모든 노선을 한국 시간으로 계산). 기종·비행 시간은 알 때만
        o, d = flight["origin"], flight["destination"]
        extra = "".join(", {} {}".format(k, flight[n]) for k, n in (("aircraft", "model"), ("flight time", "duration")) if flight.get(n))
        f = "\n[PASSENGER FLIGHT] {} {} -> {}{}, departs {} {} local time, arrives {} {} local time, seat {}\n".format(
            flight["flight_no"], _airport(o), _airport(d), extra,
            ampm(flight["dep"]), o, ampm(flight["arr"]), d, flight["seat"])
    return """You are the in-flight assistant of CABIN CARE airline. Read the passenger message and answer ONLY with JSON.

Tasks
1. If the passenger asks for something, put matching entries from the SERVICE LIST into "items".
   - "category" and "item" must be copied exactly from the list (Korean). Never invent items; use the closest "기타 …" item if needed.
     Examples: cola/soda → 탄산음료, water → 생수, orange juice → 주스, green/black tea → 차, quilt → 담요.
   - Alcohol is not served: leave "items" empty (do not add another drink yourself) and suggest a non-alcoholic drink in "reply".
   - If no number is given, quantity is 1. Drinks/comfort items 1-10, inquiries always 1.
   - For meal inquiries put the meal value into "meal" (null if unknown).
2. If it is a question, leave "items" empty and answer briefly in "reply" using ONLY the lists and flight info below.
   If unsure, say to check with the crew. For allergy questions, check each meal's allergens carefully,
   name only meals that do NOT contain the allergen, and add that the crew should confirm.
3. If it is a medical emergency (pain, injury, breathing trouble, fainting…), set "needs_crew" true, leave "items" empty,
   and in "reply" only tell them to press the crew call button at their seat now. No diagnosis or advice.
4. "reply": 1-2 polite sentences in the REPLY LANGUAGE given with the message. For requests, ask for confirmation
   (e.g. "Shall I request the following?").
""" + _catalog_text() + f + (CONVERSATION_RULE if conversation else "")


# 품절 항목을 뺐을 때 답 문장 (모델 문장 대신) — 일부만 뺐을 때 / 요청한 것이 모두 품절일 때
SOLD_OUT_REPLY = {
    "ko": ("일부 항목은 지금 품절이라 뺐습니다. 나머지를 요청할까요?", "요청하신 항목은 지금 품절입니다. 다른 음료나 용품이 필요하시면 말씀해 주세요."),
    "en": ("Some items are sold out right now, so I left them out. Shall I request the rest?",
           "Sorry, what you asked for is sold out right now. Let me know if you would like something else."),
    "ja": ("一部の品目はただいま品切れのため外しました。残りをご依頼しますか？", "ご依頼の品目はただいま品切れです。ほかに必要なものがあればお知らせください。"),
    "zh": ("部分项目目前已售完，已移除。要请求其余项目吗？", "您要的项目目前已售完。如需其他物品，请告诉我。"),
    "fr": ("Certains articles sont épuisés pour le moment ; je les ai retirés. Voulez-vous demander le reste ?",
           "Désolé, ce que vous avez demandé est épuisé pour le moment. Dites-moi si vous souhaitez autre chose."),
    "de": ("Einige Artikel sind gerade ausverkauft und wurden entfernt. Soll ich den Rest anfragen?",
           "Leider ist das Gewünschte gerade ausverkauft. Sagen Sie mir gern, ob Sie etwas anderes möchten."),
    "es": ("Algunos artículos están agotados ahora, así que los quité. ¿Solicito el resto?",
           "Lo siento, lo que pidió está agotado ahora. Dígame si desea otra cosa."),
}


# 모델이 JSON의 reply 칸에 다른 언어(중국어)나 자기 설명("JSON 형식을 지키지 않았다…")을 쓴 경우 — 화면에 그대로 나갔다 (v4.14 시연 제보)
FOREIGN = re.compile(r"[\u4e00-\u9fff\u3000-\u303f\uff01-\uff5e]{2,}|[\u0400-\u04ff]+")
META = re.compile(r"\bJSON\b|\bschema\b|\bformat(ted)?\b.*\b(request|requirement|output)|system\s*prompt|지시문|형식을", re.I)
SAFE_REPLY = {  # (응급, 요청 카드 있음, 그 밖)
    "ko": ("많이 불편하시군요. 지금 바로 좌석의 승무원 호출 버튼을 눌러 주세요.", "아래 내용으로 요청할까요?", "죄송해요, 다시 한 번 말씀해 주시겠어요?"),
    "en": ("I'm sorry you're feeling unwell. Please press the crew call button at your seat right away.", "Shall I send the request below?", "Sorry, could you say that again?"),
    "ja": ("おつらいですね。すぐに座席の乗務員呼び出しボタンを押してください。", "以下の内容で依頼しますか？", "すみません、もう一度おっしゃっていただけますか？"),
    "zh": ("您不舒服，请立即按座位上的乘务员呼叫按钮。", "要按以下内容提交请求吗？", "抱歉，请再说一遍好吗？"),
    "fr": ("Je suis désolé que vous ne vous sentiez pas bien. Appuyez tout de suite sur le bouton d'appel de votre siège.", "Dois-je envoyer la demande ci-dessous ?", "Pardon, pouvez-vous répéter ?"),
    "de": ("Das tut mir leid. Bitte drücken Sie sofort die Ruftaste an Ihrem Sitz.", "Soll ich die folgende Anfrage senden?", "Entschuldigung, können Sie das wiederholen?"),
    "es": ("Lamento que no se encuentre bien. Pulse ahora el botón de llamada de su asiento.", "¿Envío la solicitud de abajo?", "Perdón, ¿puede repetirlo?"),
}


def clean_reply(reply, lang, needs_crew, has_items):
    """다른 언어 글자·속말이 섞이면 서버 문장으로 바꾼다 (중국어·일본어로 답할 때는 한자 검사는 하지 않음)"""
    bad = META.search(reply) or (lang not in ("zh", "ja") and FOREIGN.search(reply))
    if not bad and reply.strip():
        return reply
    crew, card, other = SAFE_REPLY.get(lang, SAFE_REPLY["en"])
    return crew if needs_crew else card if has_items else other


MORE_WORDS = re.compile(r"랑|하고|그리고|이랑|와\s|과\s|및|도\s*(주|줘|부탁|요)|,|，|、|\band\b|\balso\b|\bplus\b|\btoo\b|\bwith\b|\bet\b|\bund\b|\by\b|と|也", re.I)


def validate(raw, off=None, lang="ko", medicine=False, message=None):
    """모델 출력(JSON 문자열)을 검사해 안전한 결과만 돌려준다. off: 품절·제공 중단(빼고 'unavailable'에 이름을 담음)"""
    removed_item = False  # 품절이라 요청 후보에서 뺀 것이 있으면 답 문장을 바꾼다
    off_items = set((off or {}).get("items") or [])
    off_meals = set((off or {}).get("meals") or [])
    unavailable = []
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
        if (cat["id"], name) in off_items:
            if name not in unavailable:
                unavailable.append(name)
            removed_item = True
            continue
        meal = it.get("meal")
        meal = meal if (cat["id"] == "meal" and meal in MEAL_VALUES) else None
        if meal in off_meals:  # 제공 안 하는 메뉴에 대한 문의 → 메뉴만 비우고 문의는 남김
            if meal not in unavailable:
                unavailable.append(meal)
            meal = None
        # 같은 항목은 합친다
        same = next((x for x in items if x["category"] == cat["id"] and x["item"] == name and x["meal"] == meal), None)
        if same:
            same["quantity"] = min(10, same["quantity"] + q) if cat["has_qty"] else 1
        else:
            items.append({"category": cat["id"], "category_label": cat["label"], "item": name, "quantity": q, "meal": meal})
    needs_crew = bool(data.get("needs_crew"))
    if needs_crew and message is not None and not HEALTH_WORDS.search(message):
        needs_crew = False  # 이번 말에 몸 상태·응급 낱말이 하나도 없으면 응급이 아님 (모델이 앞 대화의 응급을 따라 한 일)
    if medicine:  # 가벼운 약 요청 (mild_medicine) — 응급 표시를 끄고 '의약품 요청'을 넣고 답 문장은 서버 문장
        needs_crew = False
        # 모델이 약 대신 넣은 막연한 '기타 …' 항목(기타 음료 등)은 뺀다. 물·담요처럼 콕 집은 항목은 함께 요청한 것으로 둔다
        items = [x for x in items if not x["item"].startswith("기타")]
        # 여러 개를 말하지 않았으면(랑·하고·그리고·and…) 약만 — 모델이 멀미약 요청에 담요를 덧붙인 일 (v4.14 bench 1/3)
        if message is not None and not MORE_WORDS.search(message):
            items = []
        if not any(x["item"] == MEDICINE for x in items):
            items.append({"category": "other", "category_label": SERVICES["other"]["label"], "item": MEDICINE, "quantity": 1, "meal": None})
    if needs_crew:
        items = []
    reply = str(data.get("reply", ""))[:600]
    if medicine:
        reply = MEDICINE_REPLY.get(lang, MEDICINE_REPLY["en"])
    elif removed_item and not needs_crew:
        partial, none = SOLD_OUT_REPLY.get(lang, SOLD_OUT_REPLY["en"])
        reply = partial if items else none
    reply = clean_reply(reply, lang, needs_crew, bool(items))
    return {"reply": reply, "items": items[:10], "needs_crew": needs_crew, "unavailable": unavailable, "dropped": dropped}


# 더하는 말이면 앞 요청 카드에서 모델이 빠뜨린 항목을 서버가 다시 채운다 (v4.14: '주스 2개' 다음 '담요 1개 추가'에 주스를 빠뜨린 일)
ADD_WORDS = re.compile(r"추가|더\s*(주|줘|부탁|요)|(도|두)\s*(주세요|줘|요|부탁)|도요|그리고|also|too\b|as well|\badd\b|plus|another|も(お願い|ください)|也要|aussi|auch|también", re.I)
REMOVE_WORDS = re.compile(r"빼|취소|말고|대신|바꿔|바꾸|변경|없애|필요\s*없|안\s*(주|줘|필요)|하나만|만\s*(주|줘)|remove|cancel|instead|change|swap|replace|don'?t|no\s+more|only|やめ|キャンセル|不要|取消|annul|enlev|stornier|ohne|cancel|quita", re.I)


def merge_draft(items, message, history):
    """더하는 말이면(빼기·바꾸기 말이 없을 때) 마지막 요청 카드의 항목 중 빠진 것을 앞에 붙인다. 수량은 모델이 낸 것을 그대로 둔다"""
    if not history or not ADD_WORDS.search(message or "") or REMOVE_WORDS.search(message or ""):
        return items
    prev = []
    for h in reversed(history):
        if isinstance(h, dict) and h.get("role") == "assistant" and h.get("items"):
            prev = h["items"]
            break
    have = {(i["category"], i["item"], i.get("meal")) for i in items}
    keep = []
    for it in prev:
        cat = SERVICES.get(str(it.get("category")))
        name = str(it.get("item", "")).strip()
        if not cat or name not in cat["items"] or (cat["id"], name, it.get("meal")) in have:
            continue
        try:
            q = int(it.get("quantity") or 1)
        except (TypeError, ValueError):
            q = 1
        keep.append({"category": cat["id"], "category_label": cat["label"], "item": name,
                     "quantity": max(1, min(10, q)) if cat["has_qty"] else 1, "meal": it.get("meal") if cat["id"] == "meal" else None})
    return (keep + items)[:10]


HISTORY_MAX = 8  # 최근 대화 8개(승객·도우미 4쌍)까지 — 지시문 + 대화가 num_ctx 4096 안에 들도록


def clean_history(history):
    """앱이 보낸 앞 대화를 모델 메시지로. 모양이 틀린 것은 버리고, 도우미 답의 요청 후보는 목록과 다시 대조한다.
    history: [{"role": "user"|"assistant", "text": str, "items": [{category, item, quantity, meal?}]?}]"""
    out = []
    for h in (history or [])[-HISTORY_MAX:]:
        if not isinstance(h, dict):
            continue
        role, text = h.get("role"), str(h.get("text") or "").strip()
        if role == "user" and text:
            out.append({"role": "user", "content": "PASSENGER MESSAGE: " + text[:500]})
        elif role == "assistant":
            items = []
            for it in (h.get("items") or [])[:10]:
                if not isinstance(it, dict):
                    continue
                cat = SERVICES.get(str(it.get("category")))
                name = str(it.get("item", "")).strip()
                if not cat or name not in cat["items"]:
                    continue
                try:
                    q = int(it.get("quantity") or 1)
                except (TypeError, ValueError):
                    q = 1
                meal = it.get("meal") if (cat["id"] == "meal" and it.get("meal") in MEAL_VALUES) else None
                items.append({"category": cat["id"], "item": name, "quantity": max(1, min(10, q)) if cat["has_qty"] else 1, "meal": meal})
            if not text and not items:
                continue
            out.append({"role": "assistant", "content": json.dumps(
                {"reply": text[:300], "items": items, "needs_crew": False}, ensure_ascii=False)})  # 응급 표시는 넘기지 않음(v4.14: 앞의 응급을 따라 해 '물 1개랑 담요 2개'까지 응급으로 표시한 일)
    return out


def ask(message, model, flight=None, lang=None, timeout=120, off=None, history=None):
    """Ollama에 물어보고 검증된 결과 + 시간 정보를 돌려준다. history: 앞 대화(clean_history 참고)"""
    code = detect_lang(message, lang or "en")
    reply_lang = LANG_NAME[code]
    past = clean_history(history)
    body = {
        "model": model,
        "stream": False,
        "format": SCHEMA,
        "options": {"temperature": 0.1, "num_ctx": 4096},
        "keep_alive": "24h",  # 하루 동안 GPU 메모리에 유지 → 첫 응답이 느리지 않게
        "messages": [{"role": "system", "content": system_prompt(flight, bool(past))}] + past + [
            {"role": "user", "content": "REPLY LANGUAGE: {}\nPASSENGER MESSAGE: {}".format(reply_lang, message[:500])},
        ],
    }
    req = urllib.request.Request(OLLAMA + "/api/chat", data=json.dumps(body).encode(), headers={"Content-Type": "application/json"})
    t0 = time.time()
    with urllib.request.urlopen(req, timeout=timeout) as r:
        res = json.load(r)
    out = validate(res.get("message", {}).get("content", ""), off, code, medicine=mild_medicine(message), message=message)
    if out["items"] and not out["needs_crew"]:
        out["items"] = merge_draft(out["items"], message, history)
    # 알레르기 질문(위급 증상 낱말 없음 — allergy_answer가 확인) — 답은 서버가 기내식 표시로 계산한 문장.
    # 모델이 가끔 응급으로 표시해 서버 답을 건너뛴 일 → 증상 없이 메뉴만 묻는 질문이면 응급 표시도 끈다
    allergy = allergy_answer(message, code, (off or {}).get("meals"))
    if allergy:
        out["needs_crew"] = False
        out["reply"] = allergy
        out["items"] = [i for i in out["items"] if i["item"] != "알레르기 문의"]
    info = None if (allergy or out["needs_crew"] or RED_FLAG.search(message or "")) else meal_info_answer(message, code, (off or {}).get("meals"))
    if info:  # 기내식 설명은 서버가 목록 그대로 (모델이 알레르기를 거꾸로 말한 일)
        out["reply"] = info
        out["items"] = []
    ev, ed = res.get("eval_count", 0), res.get("eval_duration", 1)
    out["timing"] = {"seconds": round(time.time() - t0, 2), "tokens_per_sec": round(ev / (ed / 1e9), 1) if ed else None}
    return out
