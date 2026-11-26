# build_items.md + images/ → build_items.html (글 옆에 사진)
# 실행: python3 docs/presentation/make_items_page.py
# build_items.md에서 "> 사진: a.png, b.png" 줄이 있는 칸에 그 사진들이 붙는다. 글을 고친 뒤 다시 실행하면 된다.
import html, json, os, re

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "build_items.md")
OUT = os.path.join(HERE, "build_items.html")
IMG = "images"


def inline(t):
    t = html.escape(t, quote=False).replace("\n\n", "<br><br>").replace("\n", "<br>")
    t = re.sub(r"`([^`]+)`", r"<code>\1</code>", t)
    t = re.sub(r"\*\*([^*]+)\*\*", r"<b>\1</b>", t)
    t = re.sub(r"==([^=]+)==", r"<mark>\1</mark>", t)
    t = re.sub(r"“|”", '"', t)
    return t


def images_of(line):
    names = re.findall(r"[\w\-]+\.(?:png|jpg)", line)
    note = re.sub(r"[\w\-]+\.(?:png|jpg)(\([^)]*\))?", "", line.split(":", 1)[1]).strip(" ,+")
    note = re.sub(r"^[,\s]+|[,\s]+$", "", note.replace(", ,", ","))
    return [n for n in names if os.path.exists(os.path.join(HERE, IMG, n))], note


# 반복되는 머리말(발표용 예시 프롬프트, 한 일, 문제, 결과, 고친 것 …)은 색 상자와 이름표로 보여 준다
KINDS = [
    ("발표용 예시 프롬프트", "prompt", "💬"),
    ("직접 써 보고 고친 것", "fix", "🔧"),
    ("고친 것", "fix", "🔧"),
    ("한 일", "did", "✅"),
    ("기능", "feat", "🧩"),
    ("AI 답", "ai", "🤖"),
    ("연결", "link", "🔗"),
    ("문제", "prob", "⚠️"),
    ("결과", "res", "🎯"),
    ("방법", "how", "🛠"),
    ("원칙", "how", "📌"),
    ("접은 이유", "prob", "↩️"),
]


def li_html(text):
    m = re.match(r"^([^:\"“]{1,16}):\s*(.*)$", text, re.S)
    if m:
        label, rest = m.group(1).strip(), m.group(2)
        for name, cls, icon in KINDS:
            if label == name:
                return f'<li class="k k-{cls}"><span class="chip">{icon} {html.escape(label)}</span><span class="kt">{inline(rest)}</span>'
        return f'<li><b class="lab">{html.escape(label)}:</b> {inline(rest)}'
    return f"<li>{inline(text)}"


lines = open(SRC, encoding="utf-8").read().split("\n")
sections, cur = [], None
toc = []


def new_section(level, title):
    global cur
    cur = {"level": level, "title": title, "body": [], "imgs": [], "note": "", "start": i}
    sections.append(cur)


i = 0
new_section(1, "")
while i < len(lines):
    ln = lines[i]
    if ln.startswith("# "):
        cur["title"] = ln[2:]; cur["level"] = 1
    elif ln.startswith("#### "):
        sub_id = f"s{len(sections) - 1}-{sum(1 for x in toc if x[0] == 4)}"
        cur["body"].append(f'<h4 id="{sub_id}">{inline(ln[5:])}</h4>')
        toc.append((4, ln[5:], sub_id))
    elif ln.startswith("## ") or ln.startswith("### "):
        lvl = 2 if ln.startswith("## ") else 3
        title = ln[lvl + 1:]
        new_section(lvl, title)
        toc.append((lvl, title, f"s{len(sections) - 1}"))
    elif re.match(r"> (단계|큰|중간|작은) 사진:", ln):  # 글 사이에 사진 (큰 = 본문 폭, 중간 = 한 줄에 2장, 작은 = 한 줄에 4장, 단계 = 폰 화면 크기)
        imgs, _ = images_of(ln)
        cls = {"큰": "steps big", "중간": "steps mid", "작은": "steps small"}.get(re.match(r"> (\S+) 사진:", ln).group(1), "steps")
        cur["body"].append(f'<div class="{cls}">' + "".join(
            f'<figure><img src="{IMG}/{n}" loading="lazy" alt="{html.escape(n)}"></figure>' for n in imgs) + "</div>")
        cur["steps"] = cur.get("steps", []) + imgs
    elif ln.startswith("> 사진:"):
        imgs, note = images_of(ln)
        cur["imgs"] += imgs
        if note:
            cur["note"] = note
    elif ln.strip() == "---":
        pass
    elif ln.startswith("|"):
        rows = []
        while i < len(lines) and lines[i].startswith("|"):
            rows.append([c.strip() for c in lines[i].strip().strip("|").split("|")])
            i += 1
        i -= 1
        head, body = rows[0], [r for r in rows[2:]]
        t = "<table><tr class=\"th\">" + "".join(f"<th>{inline(c)}</th>" for c in head) + "</tr>"
        labels = [html.escape(re.sub(r"<[^>]+>", "", inline(c)), quote=True) for c in head]
        t += "".join("<tr>" + "".join(f'<td data-label="{labels[n] if n < len(labels) else ""}">{inline(c)}</td>' for n, c in enumerate(r)) + "</tr>" for r in body) + "</table>"
        cur["body"].append(t)
    elif re.match(r"^\s*(- |\d+\. )", ln):
        items = []
        while i < len(lines) and re.match(r"^\s*(- |\d+\. )", lines[i]):
            m = re.match(r"^(\s*)(- |\d+\. )(.*)", lines[i])
            items.append((len(m.group(1)) // 2, m.group(2).strip().endswith("."), m.group(3)))
            i += 1
            # 두 칸 들여 쓴 문단(빈 줄 사이 포함)은 바로 위 항목에 이어 붙인다 (긴 프롬프트용)
            while True:
                j = i
                while j < len(lines) and not lines[j].strip():
                    j += 1
                # 엔터로 바로 다음 줄에 이어 쓴 글(빈 줄 없이)도 같은 항목의 줄바꿈으로 본다
                plain = j == i and j < len(lines) and not re.match(r"^(#|>|\||---|\s*- |\s*\d+\. )", lines[j])
                if j < len(lines) and (plain or re.match(r"^  +\S", lines[j])) and not re.match(r"^\s*(- |\d+\. )", lines[j]):
                    gap = "\n\n" if j > i else "\n"
                    d, o, t = items[-1]
                    items[-1] = (d, o, t + gap + lines[j].strip())
                    i = j + 1
                else:
                    break
        i -= 1
        out, stack = "", []  # stack: [태그, li가 열려 있는지]
        for depth, ordered, text in items:
            while len(stack) > depth + 1:
                t, op = stack.pop()
                out += ("</li>" if op else "") + f"</{t}>"
            if len(stack) < depth + 1:
                tag = "ol" if ordered else "ul"
                out += f"<{tag}>"; stack.append([tag, False])
            elif stack[-1][1]:
                out += "</li>"
            out += li_html(text)
            stack[-1][1] = True
        while stack:
            t, op = stack.pop()
            out += ("</li>" if op else "") + f"</{t}>"
        cur["body"].append(out)
    elif ln.strip():
        para = [ln]
        while i + 1 < len(lines) and lines[i + 1].strip() and not re.match(r"^(#|>|\||\s*- |\s*\d+\. |---)", lines[i + 1]):
            i += 1; para.append(lines[i])
        cur["body"].append(f"<p>{inline(chr(10).join(para))}</p>")
    i += 1

for k, sec in enumerate(sections):
    end = sections[k + 1]["start"] if k + 1 < len(sections) else len(lines)
    sec["raw"] = "\n".join(lines[sec["start"]:end]).rstrip("\n")
RAW = {f"s{k}": sec["raw"] for k, sec in enumerate(sections)}
RAWJSON = json.dumps(RAW, ensure_ascii=False).replace("</", "<\\/")

parts = []
for k, s in enumerate(sections):
    if s["level"] == 1:
        parts.append(f"<header id=\"s{k}\" class=\"ed\"><div class=\"txt\"><h1>{inline(s['title'])}</h1>{''.join(s['body'])}</div></header>")
        continue
    tag = "h2" if s["level"] == 2 else "h3"
    imgs = "".join(
        f'<figure><img src="{IMG}/{n}" loading="lazy" alt="{html.escape(n)}"><figcaption>{html.escape(n)}</figcaption></figure>' for n in s["imgs"]
    )
    note = f'<div class="todo">📷 {inline(s["note"])}</div>' if s["note"] else ""
    side = f'<aside>{imgs}{note}</aside>' if (imgs or note) else ""
    cls = "sec lvl2" if s["level"] == 2 else "sec"
    parts.append(f'<section id="s{k}" class="ed {cls}{" has-img" if side else ""}"><div class="txt"><{tag}>{inline(s["title"])}</{tag}>{"".join(s["body"])}</div>{side}</section>')

nav = "".join(f'<a class="l{l}" href="#{k}">{inline(t)}</a>' for l, t, k in toc)
page = f"""<!doctype html><html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>CABIN CARE 요소별 제작 정리</title><style>
:root{{--ink:#0B2540;--mut:#5b6e81;--line:#e3e9ef;--bg:#fbfaf6;--card:#fff;--blue:#2F80ED}}
*{{box-sizing:border-box}}body{{margin:0;background:var(--bg);color:var(--ink);font:16px/1.7 'Apple SD Gothic Neo','Noto Sans KR',system-ui,sans-serif}}
nav{{position:fixed;top:0;left:0;bottom:0;width:250px;overflow:auto;padding:24px 16px;border-right:1px solid var(--line);background:#fff;font-size:14px}}
nav a{{display:block;color:var(--mut);text-decoration:none;padding:3px 6px;border-radius:6px}}nav a:hover{{background:#eef5ff;color:var(--ink)}}nav a.l2{{color:var(--ink);font-weight:700;margin-top:10px}}nav a.l3{{padding-left:16px}}
main{{margin-left:250px;padding:32px 40px 80px;max-width:1500px}}header h1{{font-size:32px;margin:0 0 8px}}header p{{color:var(--mut)}}
.sec{{display:grid;grid-template-columns:minmax(0,1fr);gap:28px;background:var(--card);border:1px solid var(--line);border-radius:16px;padding:22px 26px;margin:16px 0}}
.sec.has-img{{grid-template-columns:minmax(0,1fr) minmax(0,1.05fr)}}.sec.lvl2{{background:#f1f6fc;border-color:#d6e4f3}}
h2{{font-size:26px;margin:0 0 6px}}h3{{font-size:21px;margin:0 0 6px}}p{{margin:8px 0}}ul,ol{{margin:6px 0;padding-left:22px}}li{{margin:3px 0}}
.lab{{color:#0B2540}}li.k{{list-style:none;margin:10px 0 10px -22px;padding:10px 14px 10px 14px;border-radius:12px;border:1px solid transparent}}li.k .chip{{display:inline-block;font-size:13px;font-weight:800;padding:2px 11px;border-radius:999px;margin:0 0 4px;letter-spacing:-.2px}}li.k .kt{{display:block}}li.k ul,li.k ol{{margin-top:6px}}.k-prompt{{background:#f3effd;border-color:#ddd3f7!important}}.k-prompt>.chip{{background:#6c4fd8;color:#fff}}.k-prompt>.kt{{font-size:15.5px;color:#2a2152}}.k-fix{{background:#fff5ea;border-color:#f6dcbd!important}}.k-fix>.chip{{background:#e8892b;color:#fff}}.k-did{{background:#ecf7f0;border-color:#cbe9d6!important}}.k-did>.chip{{background:#2e9d5b;color:#fff}}.k-prob{{background:#fdeeee;border-color:#f5d0d0!important}}.k-prob>.chip{{background:#d64545;color:#fff}}.k-res{{background:#eaf3fd;border-color:#cbe0f7!important}}.k-res>.chip{{background:#2F80ED;color:#fff}}.k-how{{background:#f2f4f7;border-color:#dde2e8!important}}.k-how>.chip{{background:#55667a;color:#fff}}h3{{padding-left:12px;border-left:5px solid var(--blue);line-height:1.35}}.k-feat{{background:#eaf7f7;border-color:#c5e6e6!important}}.k-feat>.chip{{background:#1f8f8f;color:#fff}}.k-link{{background:#eef1fb;border-color:#cfd8f3!important}}.k-link>.chip{{background:#3b56b5;color:#fff}}.k-ai{{background:#f7f8fa;border-color:#e3e7ec!important;margin-left:0!important}}.k-ai>.chip{{background:#fff;color:#55667a;border:1px solid #cfd6de}}.k-ai>.kt{{color:#55667a;font-size:15px}}li.k:has(> ul) > .kt{{font-weight:700;font-size:16.5px}}li.k ul{{padding-left:0}}li.k li.k{{margin:8px 0;background:rgba(255,255,255,.85);padding:8px 12px}}li.k li.k .chip{{font-size:12px;padding:1px 9px;margin-right:6px}}li.k li.k:not(.k-prompt) .kt{{display:inline}}.steps{{display:flex;flex-wrap:wrap;gap:10px;align-items:flex-start;margin:8px 0 18px}}.steps figure{{flex:0 0 175px;max-width:175px}}.steps figure.wide{{flex:0 0 330px;max-width:330px}}.steps.big figure,.steps.big figure.wide{{flex:1 1 100%;max-width:1000px}}.steps.mid{{justify-content:center}}.steps.mid figure{{flex:0 1 calc(50% - 6px);max-width:calc(50% - 6px)}}.steps.small figure{{flex:0 1 calc(25% - 8px);max-width:calc(25% - 8px)}}@media(max-width:700px){{.steps.small figure{{flex-basis:calc(50% - 5px);max-width:calc(50% - 5px)}}.steps.mid figure{{flex-basis:100%;max-width:100%}}}}h4{{font-size:17px;margin:16px 0 4px;color:#1d4f86}}h4:before{{content:'▸ ';color:var(--blue)}}mark{{background:#fff1a8;padding:0 3px;border-radius:4px}}nav a.l4{{padding-left:28px;font-size:13px}}.tb{{display:flex;flex-wrap:wrap;gap:6px;margin:6px 0}}.tb button{{font:600 13px inherit;border:1px solid #d6dde5;background:#fff;border-radius:8px;padding:4px 10px;cursor:pointer}}.tb button:hover{{background:#eef5ff}}.tb .sep{{width:1px;background:#d6dde5;margin:0 2px}}code{{background:#eef2f6;padding:1px 6px;border-radius:5px;font-size:14px}}table{{border-collapse:collapse;width:100%;margin:10px 0;font-size:15px}}th,td{{border:1px solid var(--line);padding:8px 10px;text-align:left;vertical-align:top}}th{{background:#f4f7fa}}
aside{{display:flex;flex-wrap:wrap;gap:12px;align-content:flex-start}}figure{{margin:0;flex:1 1 150px;max-width:260px;cursor:zoom-in}}figure img{{width:100%;border-radius:10px;border:1px solid var(--line);background:#fff;display:block}}
figure.wide{{max-width:100%;flex-basis:100%}}figcaption{{font-size:11px;color:var(--mut);margin-top:3px;word-break:break-all}}.todo{{flex-basis:100%;font-size:14px;color:#b9770e;background:#fff7e6;border-radius:10px;padding:8px 12px}}
#zoom{{position:fixed;inset:0;background:rgba(11,37,64,.85);display:none;align-items:center;justify-content:center;z-index:9;cursor:zoom-out;padding:24px}}#zoom img{{max-width:96vw;max-height:94vh;border-radius:10px;background:#fff}}
@media (max-width:900px){{nav{{display:none}}main{{margin-left:0;padding:16px}}.sec.has-img{{grid-template-columns:1fr}}}}
figcaption{{display:none}}.editing figcaption{{display:block}}figure{{position:relative}}figure:after{{content:"⤢";position:absolute;right:6px;top:6px;width:24px;height:24px;border-radius:7px;background:rgba(11,37,64,.55);color:#fff;font-size:14px;line-height:24px;text-align:center;opacity:.75;pointer-events:none}}figure:hover:after{{opacity:1}}nav a.on{{background:#eaf3fd;color:var(--blue);font-weight:700}}#totop{{position:fixed;right:18px;bottom:76px;z-index:7;width:44px;height:44px;border-radius:50%;border:1px solid var(--line);background:#fff;color:var(--ink);font-size:20px;box-shadow:0 4px 14px rgba(11,37,64,.15);cursor:pointer;display:none}}#totop.show{{display:block}}#tocbtn{{display:none}}header .txt p{{background:#f4f8fd;border:1px solid #d6e4f3;border-left:5px solid var(--blue);border-radius:12px;padding:14px 18px;color:#34495e}}header .txt p mark{{background:none;padding:0}}header .txt p strong{{font-weight:600}}@media (max-width:700px){{table,tbody,tr,td{{display:block;width:100%}}tr.th{{display:none}}table{{border:0}}tr{{border:1px solid var(--line);border-radius:12px;margin:0 0 10px;padding:8px 12px;background:#fff}}td{{border:0;padding:4px 0}}td:before{{content:attr(data-label);display:block;font-size:12.5px;font-weight:800;color:var(--mut)}}td:first-child{{font-weight:700;font-size:16px}}td:first-child:before{{display:none}}.steps.small figure{{flex-basis:100%!important;max-width:100%!important}}#tocbtn{{display:block;position:fixed;left:12px;top:12px;z-index:8;border:1px solid var(--line);background:#fff;color:var(--ink);border-radius:999px;padding:7px 14px;font:700 14px inherit;box-shadow:0 4px 14px rgba(11,37,64,.15)}}nav.open{{display:block;z-index:9;width:82%;box-shadow:0 0 0 100vmax rgba(11,37,64,.35);padding-top:60px}}header{{padding-top:40px}}main > [id]{{scroll-margin-top:60px}}}}
</style><!--EDIT--><style>
#ebar{{position:fixed;right:18px;bottom:18px;z-index:8;display:flex;gap:8px;align-items:center}}#ebar button,.eb button{{font:700 14px inherit;border-radius:999px;padding:9px 16px;border:1.5px solid #F2994A;background:#fff;color:#c26a1b;cursor:pointer}}
#ebar button.on{{background:#F2994A;color:#fff}}#emsg{{font-size:13px;color:#c26a1b;background:#fff;border-radius:8px;padding:4px 8px}}
.editing .ed{{outline:2px dashed #F2994A;outline-offset:4px}}.ebtn{{display:none;float:right;font-size:13px;border:1.5px solid #F2994A;background:#fff7e6;color:#c26a1b;border-radius:999px;padding:4px 12px;cursor:pointer}}.editing .ebtn{{display:inline-block}}
.ebox textarea{{width:100%;min-height:260px;font:15px/1.6 ui-monospace,Menlo,monospace;border:1.5px solid #F2994A;border-radius:10px;padding:12px;resize:vertical}}.ebox .eb{{display:flex;gap:8px;margin-top:8px}}.ebox .hint{{font-size:13px;color:#5b6e81;margin:6px 0}}
</style><!--/EDIT--></head><body><nav>{nav}</nav><main>{''.join(parts)}</main><div id="zoom"><img alt=""></div><button id="tocbtn" type="button">☰ 목차</button><button id="totop" type="button" aria-label="맨 위로">↑</button><!--EDIT--><div id="ebar"><span id="emsg" hidden></span><button id="etoggle" type="button">✏️ 글 고치기</button></div>
<script type="application/json" id="raw">{RAWJSON}</script>
<script>
(function(){{
var RAW=JSON.parse(document.getElementById('raw').textContent),on=false,msg=document.getElementById('emsg'),tg=document.getElementById('etoggle');
document.querySelectorAll('.ed').forEach(function(sec){{var b=document.createElement('button');b.className='ebtn';b.type='button';b.textContent='✏️ 이 칸 고치기';b.onclick=function(){{openBox(sec);}};var t=sec.querySelector('.txt');t.insertBefore(b,t.firstChild);}});
tg.onclick=function(){{on=!on;document.body.classList.toggle('editing',on);tg.classList.toggle('on',on);msg.hidden=!on;msg.textContent='고칠 칸의 [✏️ 이 칸 고치기]를 누르세요';}};
function openBox(sec){{var t=sec.querySelector('.txt');if(sec.querySelector('.ebox'))return;var box=document.createElement('div');box.className='ebox';
box.innerHTML='<div class="hint">글자를 고르거나 커서를 둔 뒤 단추를 누르세요. Enter = 줄바꿈. 상자 안 작은 상자는 ◦ 하위 항목을 누른 뒤 상자 단추를 누르세요. &quot;&gt; 사진:&quot; 줄의 파일 이름은 그대로 두세요.</div>'+
'<div class="tb"><button data-w="**" title="Cmd+B"><b>굵게</b></button><button data-w="=="><mark>형광펜</mark></button><span class="sep"></span>'+
'<button data-l="#### ">목차 소제목</button><button data-l="- ">• 항목</button><button data-l="  - ">◦ 하위 항목</button><span class="sep"></span>'+
'<button data-l="- 발표용 예시 프롬프트: ">💬 발표용 예시 프롬프트</button><button data-l="- 한 일: ">✅ 한 일</button><button data-l="- 문제: ">⚠️ 문제</button><button data-l="- 결과: ">🎯 결과</button><button data-l="- 고친 것: ">🔧 고친 것</button><button data-l="- 방법: ">🛠 방법</button><button data-l="- 기능: ">🧩 기능</button><button data-l="- AI 답: ">🤖 AI 답</button><button data-l="- 연결: ">🔗 연결</button></div><textarea></textarea><div class="eb"><button type="button" class="sv">저장</button><button type="button" class="cc">취소</button></div>';
var ta=box.querySelector('textarea');ta.value=RAW[sec.id];
function wrap(m){{var a=ta.selectionStart,b=ta.selectionEnd,v=ta.value,sel=v.slice(a,b)||'글자';ta.value=v.slice(0,a)+m+sel+m+v.slice(b);ta.focus();ta.selectionStart=a+m.length;ta.selectionEnd=a+m.length+sel.length;}}
function line(pre){{var v=ta.value,a=ta.selectionStart,b=ta.selectionEnd,s0=v.lastIndexOf('\\n',a-1)+1,e0=v.indexOf('\\n',b);if(e0<0)e0=v.length;
var ls=v.slice(s0,e0).split('\\n').map(function(L){{var ind=L.match(/^\\s*/)[0],bare=L.replace(/^\\s*(#### |- (발표용 예시 프롬프트|한 일|문제|결과|고친 것|방법|기능|AI 답|연결): |- )/,'');return (/^- \\S+.*: $/.test(pre)?ind:'')+pre+bare;}});var out=ls.join('\\n');ta.value=v.slice(0,s0)+out+v.slice(e0);ta.focus();ta.selectionStart=s0;ta.selectionEnd=s0+out.length;}}
box.querySelectorAll('.tb button').forEach(function(bt){{bt.type='button';bt.onclick=function(){{bt.dataset.w?wrap(bt.dataset.w):line(bt.dataset.l);}};}});
ta.addEventListener('keydown',function(e){{if((e.metaKey||e.ctrlKey)&&e.key==='b'){{e.preventDefault();wrap('**');}}}});t.style.display='none';sec.insertBefore(box,sec.firstChild);
box.querySelector('.cc').onclick=function(){{box.remove();t.style.display='';}};
box.querySelector('.sv').onclick=function(){{var v=box.querySelector('textarea').value;msg.textContent='저장하는 중…';
fetch('/save',{{method:'POST',headers:{{'Content-Type':'application/json'}},body:JSON.stringify({{id:sec.id,old:RAW[sec.id],text:v}})}}).then(function(r){{if(!r.ok)return r.text().then(function(e){{throw new Error(e);}});location.hash=sec.id;location.reload();}}).catch(function(e){{msg.textContent='저장 실패: '+(e.message||'편집 서버가 꺼져 있어요');}});}};}}
if(location.hash){{var el=document.querySelector(location.hash);if(el)setTimeout(function(){{el.scrollIntoView();}},50);}}
}})();
</script><!--/EDIT-->
<script>
document.querySelectorAll('figure img').forEach(function(im){{im.addEventListener('load',function(){{if(im.naturalWidth>im.naturalHeight*1.1)im.parentNode.classList.add('wide');}});if(im.complete&&im.naturalWidth>im.naturalHeight*1.1)im.parentNode.classList.add('wide');}});
var nv=document.querySelector('nav'),tb=document.getElementById('tocbtn'),tp=document.getElementById('totop');
tb.addEventListener('click',function(){{nv.classList.toggle('open');tb.textContent=nv.classList.contains('open')?'✕ 닫기':'☰ 목차';}});
nv.addEventListener('click',function(e){{if(e.target.closest('a')&&nv.classList.contains('open')){{nv.classList.remove('open');tb.textContent='☰ 목차';}}}});
tp.addEventListener('click',function(){{window.scrollTo({{top:0,behavior:'smooth'}});}});
var links={{}};nv.querySelectorAll('a').forEach(function(a){{links[a.getAttribute('href').slice(1)]=a;}});
var secs=[].slice.call(document.querySelectorAll('main > [id]'));
function mark(){{tp.classList.toggle('show',scrollY>900);var cur=null;for(var i=0;i<secs.length;i++){{if(secs[i].getBoundingClientRect().top<=120)cur=secs[i].id;else break;}}
nv.querySelectorAll('a.on').forEach(function(a){{a.classList.remove('on');}});var a=cur&&links[cur];if(a){{a.classList.add('on');if(!nv.classList.contains('open')){{var r=a.getBoundingClientRect();if(r.top<60||r.bottom>innerHeight-40)nv.scrollTop+=r.top-innerHeight/2;}}}}}}
window.addEventListener('scroll',mark,{{passive:true}});mark();
var z=document.getElementById('zoom');document.querySelectorAll('figure').forEach(function(f){{f.addEventListener('click',function(){{z.querySelector('img').src=f.querySelector('img').src;z.style.display='flex';}});}});z.addEventListener('click',function(){{z.style.display='none';}});
</script></body></html>"""
open(OUT, "w", encoding="utf-8").write(page)
print("만듦:", OUT, "칸", len(sections) - 1, "사진", sum(len(s["imgs"]) for s in sections))
