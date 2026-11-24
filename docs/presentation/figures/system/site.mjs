// 인터넷에 올릴 판 만들기 → site/ (cabin-care-flow.dejavahi.com)
// 실행: node docs/presentation/figures/system/site.mjs  (먼저 build.mjs로 두 판을 만들어 둘 것)
// 올리기: 이 폴더에서 npx wrangler@4 deploy
// 인터넷 판에는 저장 서버가 없으므로 [✏️ 글자 고치기]·[저장]을 숨긴다.
import { readFileSync, writeFileSync, mkdirSync, rmSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const HERE = dirname(fileURLToPath(import.meta.url));
const OUT = join(HERE, "site");
const HIDE = "<style>[data-edit],[data-save],[data-msg]{display:none!important}</style>";
rmSync(OUT, { recursive: true, force: true });
mkdirSync(join(OUT, "dark"), { recursive: true });
const pub = (src, dst) => writeFileSync(join(OUT, dst), readFileSync(join(HERE, src), "utf8").replace("</head>", HIDE + "</head>"));
pub("system-light.html", "index.html");
pub("system.html", "dark/index.html");
writeFileSync(join(OUT, "robots.txt"), "User-agent: *\nDisallow: /\n");
console.log("site/ 준비 완료: index.html(밝은 판), dark/index.html(어두운 판)");
