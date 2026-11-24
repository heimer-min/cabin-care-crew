# 요소별 제작 정리 페이지 편집 서버 (이 컴퓨터에서만, http://localhost:5191/build_items.html)
# 실행: python3 docs/presentation/making/edit_server.py   (끄려면 Ctrl + C)
# 페이지의 [✏️ 글 고치기] → [✏️ 이 칸 고치기] → [저장]을 누르면 build_items.md의 그 칸을 바꾸고 페이지를 다시 만든다.
import http.server, json, os, shutil, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)  # docs/presentation
MD = os.path.join(ROOT, "build_items.md")
BACKUP = os.path.join(ROOT, ".backup")
PORT = int(os.environ.get("PORT", "5191"))


class H(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a, **k):
        super().__init__(*a, directory=ROOT, **k)

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def do_POST(self):
        if self.path != "/save":
            self.send_error(404); return
        try:
            body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))).decode("utf-8"))
            old, new = body["old"], body["text"].replace("\r\n", "\n").rstrip("\n")
            md = open(MD, encoding="utf-8").read()
            if md.count(old) != 1:
                raise ValueError("이 칸의 원래 글을 찾지 못했어요. 페이지를 새로고침한 뒤 다시 고쳐 주세요.")
            os.makedirs(BACKUP, exist_ok=True)
            shutil.copy(MD, os.path.join(BACKUP, time.strftime("build_items-%Y%m%d-%H%M%S.md")))
            open(MD, "w", encoding="utf-8").write(md.replace(old, new, 1))
            subprocess.run([sys.executable, os.path.join(ROOT, "make_items_page.py")], check=True)
            self.send_response(200); self.send_header("Content-Type", "application/json"); self.end_headers()
            self.wfile.write(b'{"ok":true}')
            print("저장:", body.get("id"))
        except Exception as e:
            msg = str(e).encode("utf-8")
            self.send_response(500); self.send_header("Content-Type", "text/plain; charset=utf-8"); self.end_headers()
            self.wfile.write(msg)


print(f"편집 서버: http://localhost:{PORT}/build_items.html")
http.server.ThreadingHTTPServer(("127.0.0.1", PORT), H).serve_forever()
