// 그림 미리보기 + 글자 저장 서버 (이 컴퓨터에서만, http://localhost:5190)
// 실행: node docs/presentation/figures/system/edit-server.mjs
// 페이지의 [✏️ 글자 고치기] → [저장]을 누르면 texts.json에 합쳐 저장하고, 밝은 판·어두운 판을 다시 만든다.
import { createServer } from "node:http";
import { readFileSync, writeFileSync, existsSync } from "node:fs";
import { join, dirname, extname, normalize } from "node:path";
import { fileURLToPath } from "node:url";
import { execFileSync } from "node:child_process";

const HERE = dirname(fileURLToPath(import.meta.url));
const PORT = Number(process.env.PORT || 5190);
const TEXTS = join(HERE, "texts.json");
const TYPES = { ".html": "text/html; charset=utf-8", ".jpg": "image/jpeg", ".png": "image/png", ".json": "application/json", ".mjs": "text/javascript" };

function rebuild() {
  for (const args of [["--light"], []]) execFileSync(process.execPath, [join(HERE, "build.mjs"), ...args], { stdio: "inherit" });
}

createServer((req, res) => {
  if (req.method === "POST" && req.url === "/save") {
    let body = "";
    req.on("data", (c) => { body += c; if (body.length > 2e6) req.destroy(); });
    req.on("end", () => {
      try {
        const edits = JSON.parse(body);
        const cur = existsSync(TEXTS) ? JSON.parse(readFileSync(TEXTS, "utf8")) : { name: {}, steps: {}, ui: {} };
        Object.assign(cur.name, edits.name || {});
        cur.ui = { ...(cur.ui || {}), ...(edits.ui || {}) };
        for (const [k, v] of Object.entries(edits.steps || {})) cur.steps[k] = { ...(cur.steps[k] || {}), ...v };
        writeFileSync(TEXTS, JSON.stringify(cur, null, 2) + "\n");
        rebuild();
        res.writeHead(200, { "Content-Type": "application/json" }).end('{"ok":true}');
        console.log("저장:", Object.keys(edits.steps || {}).length, "단계,", Object.keys(edits.name || {}).length, "이름표");
      } catch (e) {
        console.error(e);
        res.writeHead(500).end(String(e));
      }
    });
    return;
  }
  const path = decodeURIComponent((req.url || "/").split("?")[0]);
  const file = normalize(join(HERE, path === "/" ? "system-light.html" : path));
  if (!file.startsWith(HERE) || !existsSync(file)) { res.writeHead(404).end("없음"); return; }
  res.writeHead(200, { "Content-Type": TYPES[extname(file)] || "application/octet-stream", "Cache-Control": "no-store" }).end(readFileSync(file));
}).listen(PORT, "127.0.0.1", () => console.log(`그림 편집 서버: http://localhost:${PORT}`));
