# 젯슨 로컬 AI 서버 처음부터 세팅하기

새 젯슨(또는 초기화한 젯슨)에서 CABIN CARE AI 서버를 다시 만드는 순서입니다. 2026년 11월 18일에 실제로 한 순서 그대로이고, 왜 이렇게 했는지는 [개발 기록 20장](../docs/DEVELOPMENT_LOG.md)과 [설계서](../docs/DESIGN_V33.md)에 있습니다.

명령어는 **Mac의 터미널, 프로젝트 폴더(`cabin-care-crew`)**에서 실행합니다. 젯슨 주소·계정이 다르면 각 명령 앞의 `hi_xavier@192.168.50.2`를 바꾸거나, 스크립트는 `JETSON=계정@주소 sh ...`처럼 넘깁니다.

## 0. 준비물
| 항목 | 이번에 쓴 것 |
|---|---|
| 기기 | Jetson AGX Xavier 32GB, JetPack 5.1.3(L4T R35.5.0), Ubuntu 20.04, NVMe |
| 네트워크 | Mac과 같은 공유기. 공유기에서 젯슨 IP를 고정(DHCP 예약)해 두면 편함 |
| 필요한 것 | 젯슨 계정 비밀번호(sudo), 인터넷 |

젯슨 IP를 모르면 젯슨 터미널에서 `hostname -I`, 또는 Mac에서 같은 공유기 기기를 훑어 NVIDIA 제조사 번호(`48:b0:2d`)를 찾습니다.

## 1. Mac → 젯슨 SSH 키 등록 (비밀번호는 이번 한 번만)
```bash
ssh-copy-id -i ~/.ssh/id_ed25519.pub hi_xavier@192.168.50.2
```
확인(비밀번호 없이 이름이 나오면 성공):
```bash
ssh hi_xavier@192.168.50.2 whoami
```

## 2. Ollama 설치 (GPU용, 비밀번호 입력)
설치 스크립트가 압축 도구 `zstd`를 요구하므로 함께 설치합니다.
```bash
ssh -t hi_xavier@192.168.50.2 "sudo apt-get install -y zstd && curl -fsSL https://ollama.com/install.sh | sh"
```
GPU를 인식했는지 확인(`library=CUDA ... description=Xavier`가 보이면 성공):
```bash
ssh hi_xavier@192.168.50.2 "journalctl -u ollama --no-pager | grep 'inference compute' | tail -1"
```
Ollama는 젯슨 안(127.0.0.1:11434)에서만 열리고, 재부팅하면 자동으로 켜집니다.

## 3. 모델 받기 (약 4.7GB)
```bash
ssh hi_xavier@192.168.50.2 "ollama pull qwen2.5:7b"
```
다른 모델과 비교해 보려면 `exaone3.5:7.8b`, `qwen2.5:3b`도 받은 뒤 `bench.py`를 돌립니다(아래 6).

## 4. Docker 권한 (비밀번호 입력, 한 번만)
계정을 docker 그룹에 넣어 이후 배포를 비밀번호 없이 합니다.
```bash
ssh -t hi_xavier@192.168.50.2 "sudo usermod -aG docker hi_xavier"
```

## 5. AI API 서버 배포
목록 파일을 앱과 맞춘 뒤(서비스·기내식을 바꿨을 때만 필요) 배포합니다. 마지막에 `{"ok":true,...}`가 나오면 성공.
```bash
dart run tool/export_catalog.dart
```
```bash
sh ai-server/deploy.sh
```
컨테이너 이름 `cabin-ai`, 포트 8787(집 안에서만), 재부팅 자동 시작. 코드를 고치면 `deploy.sh`만 다시 실행합니다.

**공개 주소는 내 도메인 + Cloudflare 고정 터널입니다 (v4.14).** `https://ai.dejavahi.com` → 고객 앱용 :8787, `https://ai-demo.dejavahi.com` → 시연용 :8788. 젯슨 컨테이너 `cabin-cf`(cloudflared 2026.11.1, 재부팅 자동 시작)가 Cloudflare 서울에 붙습니다.
- 처음 만들기: Cloudflare 대시보드 **Networking → Tunnels → Create a tunnel → Cloudflared**(이름 cabin-ai) → Mac 프로젝트 폴더에서 `sh ai-server/cf_tunnel.sh`(설치 명령이나 토큰을 붙여 넣으면 화면에 안 보이게 받아 젯슨에만 넣음). 터널 ID(36자)는 토큰이 아닙니다.
- 주소 연결: 터널 → **Routes → Add route → Published application**, Service URL은 **`http://127.0.0.1:8787`** / **`http://127.0.0.1:8788`** (`https`로 하면 502, `localhost`는 젯슨에서 IPv6로 풀려 닿지 않음).
- DB 등록: 포트폴리오 `python3 ai-server/publish_url.py`(기본이 내 도메인), 시연 `supabase/demo/ai_url.sql`.
- **Funnel(`https://hi-xavier.taild87456.ts.net`, `:8443`)과 Cloudflare 임시 터널(`cabin-tunnel`)은 v4.14에서 껐습니다**(열린 문을 줄이려고). 지금 젯슨으로 들어오는 공개 주소는 `ai.dejavahi.com`·`ai-demo.dejavahi.com` 둘뿐입니다. Tailscale 자체는 집 밖에서 SSH로 들어오는 길이라 그대로 둡니다. 다시 켜야 하면 아래 Funnel 절의 `tailscale funnel --bg` / `start_tunnel.sh`.
- Cloudflare는 파이썬 기본 접속 표시 `Python-urllib`를 막습니다(오류 1010). 스크립트는 다른 이름을 씁니다.

**AI 서버는 두 개입니다 (v4.13).** AI 모델(Ollama)은 하나를 같이 쓰고, 서버만 각자 다른 Supabase를 봅니다.

| 서버 | 포트 | 공개 주소 | 보는 DB | 배포 |
|---|---|---|---|---|
| `cabin-ai` (고객 앱) | 8787 | `https://hi-xavier.taild87456.ts.net` | 포트폴리오 (이 폴더 config.dart) | `sh ai-server/deploy.sh` |
| `cabin-ai-demo` (QR 웹 시연) | 8788 | `https://hi-xavier.taild87456.ts.net:8443` | 시연용 (시연 브랜치 `origin/demo-paris`의 config.dart) | `sh ai-server/deploy.sh --demo` |

**지시문을 고치며 바로 시험하기 (v4.13)** — Mac 프로젝트 폴더에서 `sh ai-server/dev.sh`. 이 Mac에서 AI 서버를 띄우고(파일을 저장하면 자동으로 다시 읽음) 모델은 젯슨 Ollama를 SSH 터널로 빌려 씁니다. 브라우저에 **AI 시험 화면** `http://localhost:8790/playground`가 열립니다: 승객처럼 말하기(좌석 QR 기체·좌석·언어, 앞 대화 함께), 요청 카드·버린 항목·품절·응급·시간·받은 JSON, `같은 조건으로 3번 더`(답이 흔들리는지), `지시문 보기`(모델이 받는 지시문 그대로), 서버 고르기(이 Mac / 젯슨 시연용 / 젯슨 고객 앱용). 기본은 시연 DB, `--portfolio`면 포트폴리오 DB. 끝내기는 Ctrl-C. 젯슨의 두 서버는 그대로 돌고, 마음에 들면 `bench.py`로 예전 지시문과 나란히 점검한 뒤 배포합니다.

서비스 목록은 서버마다 따로입니다: 고객 앱용 `catalog.json`(`dart run tool/export_catalog.dart`), 시연용 `catalog_demo.json`(시연 브랜치 목록이 바뀌면 `python3 ai-server/catalog_from_dart.py <시연 브랜치의 service_catalog.dart> ai-server/catalog_demo.json` → `deploy.sh --demo`).

시연용 서버는 **두 트랙**(`GENERAL=1`, v4.14)으로 뜹니다: 서비스 요청은 예전 그대로, 그 밖의 질문은 일반 대화 + 날씨·뉴스·항공권 링크·항공 상식(`faq_aviation.json`). 젯슨이 인터넷(Open-Meteo·Google 뉴스)에 나갈 수 있어야 합니다. 고객 앱용은 꺼져 있어 v4.13과 같습니다.

**장소 검색 키 (v4.14)**: 카카오 디벨로퍼스(앱 → 앱 키의 REST API 키, 제품 설정 → 카카오맵 ON)와 Google Cloud(프로젝트 cabin-care-ai, Places API (New) 사용, API 키는 Places API (New)만 허용)에서 받은 키를 Mac에서 `sh ai-server/set_key.sh kakao` / `… google`로 넣습니다. 화면에 안 보이게 받아 젯슨에서 시험 검색 후 `~/cabin-ai/secrets.env`(권한 600)에만 저장, 그 뒤 `sh ai-server/deploy.sh --demo`. 시연용 컨테이너만 읽습니다. 하루 상한은 서버가(기본 Google 추천 30·장소 찾기 100·경로 100, 카카오 2,000) — Google 콘솔의 하루 할당량은 조정 불가. 사용량 확인·상한 변경은 운영 페이지 `관리 → AI 사용량`(v4.14). 기록은 `~/cabin-ai/data/cabin-ai*/usage.db`(deploy.sh가 컨테이너 `/data`로 붙임).

**동시 처리 수 (v4.14)**: Ollama는 `OLLAMA_NUM_PARALLEL=3`(질문 3개를 함께 처리)으로 켜 둡니다. 바꾸기·되돌리기는 Mac에서 `sh ai-server/parallel.sh 3` / `… 1`(젯슨 sudo 비밀번호, 두 AI가 10~20초 멈춤). 설정 파일 `/etc/systemd/system/ollama.service.d/parallel.conf`. 6명 동시의 마지막 대기 56초 → 28~41초, 한 명씩은 그대로.

코드를 고쳤으면 `sh ai-server/deploy.sh --all`(두 개 차례로). 한쪽을 배포해도 다른 쪽은 멈추지 않습니다. 끝에 나오는 `/health`의 `"supabase"` 값(프로젝트 주소 앞 이름)으로 어느 DB인지 확인합니다.
시연용 공개 주소는 처음 한 번 `ssh -t hi_xavier@192.168.50.2 'sudo tailscale funnel --bg --https=8443 8788'`로 열었고(재부팅 유지), 시연 DB의 `app_config.ai_url`은 `supabase/demo/ai_url.sql`로 등록합니다.

## 6. 점검
- 모델 정답률·속도(질문 12개 + 품절 상황 2개 = 14개, 젯슨에서 실행, 지금 14/14). 모델 없이 검증 코드만 시험: Mac에서 `python3 ai-server/test_assistant.py`:
```bash
scp ai-server/assistant.py ai-server/bench.py ai-server/catalog.json hi_xavier@192.168.50.2:~/cabin-ai/ && ssh hi_xavier@192.168.50.2 "cd ~/cabin-ai && python3 bench.py qwen2.5:7b"
```
- API 서버(로그인·횟수 제한·요청 해석·남의 티켓 차단, 9개). `tool/.test_accounts.json`의 테스트 회원이 필요합니다(먼저 `dart run tool/smoke_test.dart`를 한 번 실행하면 만들어짐).
```bash
python3 ai-server/test_api.py
```

## 7. 밖에서 접속: 고정 공개 주소(Tailscale Funnel) + 주소 등록
젯슨은 집 공유기 안에 있으므로, 공유기 포트를 열지 않고 **Tailscale Funnel**로 인터넷에 내놓습니다. Funnel 주소는 **재부팅해도 바뀌지 않고**, Tailscale에 가입하지 않은 사람도 열 수 있는 공개 HTTPS 주소입니다. 시연 때 누구의 폰이든 고객 앱만 있으면 AI를 쓸 수 있습니다. (8장의 Tailscale 설치가 먼저 되어 있어야 합니다.)

처음 한 번만 (Mac 터미널, 프로젝트 폴더에서 — 젯슨 sudo 비밀번호를 묻습니다):
```bash
ssh -t hi_xavier@192.168.50.2 'sudo tailscale funnel --bg 8787'
```
- 처음이면 `Funnel is not enabled on your tailnet` 과 함께 승인 링크가 나옵니다. 링크를 브라우저에서 열어 허용하면 이어서 `Available on the internet: https://hi-xavier.taild87456.ts.net/` 이 나옵니다.
- `--bg` 라서 설정이 젯슨에 저장되고 재부팅해도 다시 켜집니다. 끄기: `ssh -t hi_xavier@192.168.50.2 'sudo tailscale funnel --https=443 off'`

주소 등록 (처음 한 번, 또는 주소를 바꿨을 때만):
```bash
python3 ai-server/publish_url.py
```
`publish_url.py`는 젯슨의 Tailscale 이름을 읽어 Funnel 주소를 만들고, `/health`가 응답하는지 확인한 뒤, 승무원 계정 crew01(`tool/.crew_accounts.json`)로 로그인해 Supabase `app_config.ai_url`에 넣습니다. 앱은 이 값을 읽으므로 다시 빌드할 필요가 없습니다.
- crew01 비밀번호를 운영 페이지에서 초기화했다면 `tool/.crew_accounts.json`도 직접 고쳐야 스크립트가 로그인합니다. 대신 Supabase SQL Editor에서 한 줄로 등록해도 됩니다(비밀번호 불필요):
  `update public.app_config set value = 'https://hi-xavier.taild87456.ts.net', updated_at = now() where key = 'ai_url';`
- 바깥 주소로 점검: `python3 ai-server/test_api.py https://hi-xavier.taild87456.ts.net`

예비: Cloudflare 임시 터널(`cabin-tunnel` 컨테이너)도 그대로 켜져 있습니다. 주소가 켜질 때마다 바뀌므로 Funnel이 안 될 때만 `sh ai-server/start_tunnel.sh` → `python3 ai-server/publish_url.py --cloudflare` 로 씁니다.

## 8. 집 밖(카페 등)에서 젯슨 작업: Tailscale
젯슨 주소 192.168.50.2는 집 공유기 안에서만 통합니다. 밖에서도 SSH·배포·모델 비교를 하려고 Mac과 젯슨을 **Tailscale**(무료 개인용 가상 사설망)에 넣었습니다. 공유기 포트는 열지 않고, 같은 Tailscale 계정에 로그인한 기기만 접속할 수 있습니다. 젯슨 전원과 집 인터넷은 켜져 있어야 합니다.

| 항목 | 값 |
|---|---|
| 젯슨의 Tailscale 이름 | `hi-xavier` (100.118.74.5) — 젯슨 시스템 이름(`ubuntu`)·사용자(`hi_xavier`)와는 별개. 밑줄은 못 써서 `hi-xavier` |
| Mac | 메뉴 막대 Tailscale 앱이 켜져(Connected) 있어야 함 |
| 젯슨 | `tailscaled` 서비스, 재부팅해도 자동으로 켜짐 |

처음 설치(집 와이파이에서, 비밀번호 입력 + 마지막에 뜨는 주소를 같은 계정으로 승인):
```bash
scp ai-server/install_tailscale.sh hi_xavier@192.168.50.2:~/ && ssh -t hi_xavier@192.168.50.2 'sh ~/install_tailscale.sh'
```

밖에서 쓰기 — **명령은 집에서와 같습니다.** `deploy.sh`·`start_tunnel.sh`·`publish_url.py`·`test_api.py`는 192.168.50.2로 바로 안 되면 자동으로 `hi-xavier`로 접속합니다(`ai-server/jetson_host.sh`). 직접 들어가려면:
```bash
ssh hi_xavier@hi-xavier
```
모델 비교도 같은 방식으로:
```bash
scp ai-server/assistant.py ai-server/bench.py ai-server/catalog.json hi_xavier@hi-xavier:~/cabin-ai/ && ssh hi_xavier@hi-xavier "cd ~/cabin-ai && python3 bench.py qwen2.5:7b"
```
- 휴대폰 핫스팟에서 확인(2026-11-19): 집 주소는 안 닿고 `hi-xavier`로 SSH·`http://hi-xavier:8787/health`·컨테이너 확인 모두 됨, 중계 없이 직접 연결 약 76ms.
- 카페·회사 와이파이 중 일부는 이런 연결을 막을 수 있습니다 → 휴대폰 핫스팟으로.
- 기기 이름 바꾸기: `ssh -t hi_xavier@hi-xavier 'sudo tailscale set --hostname=새이름'` (또는 Tailscale 관리 페이지).

## 자주 쓰는 확인
| 하고 싶은 것 | 명령 |
|---|---|
| 서버 상태 | `ssh hi_xavier@192.168.50.2 "docker ps; curl -s localhost:8787/health"` |
| AI 서버 로그 | `ssh hi_xavier@192.168.50.2 "docker logs --tail 50 cabin-ai"` |
| Funnel 상태·주소 | `ssh hi_xavier@192.168.50.2 "tailscale funnel status"` |
| (예비) 지금 Cloudflare 터널 주소 | `ssh hi_xavier@192.168.50.2 "docker logs cabin-tunnel 2>&1 \| grep -o 'https://[a-z0-9-]*.trycloudflare.com' \| tail -1"` |
| AI 끄기(앱 버튼만 비활성) | `python3 ai-server/publish_url.py --off` |
| 메모리에 올라간 모델 | `ssh hi_xavier@192.168.50.2 "ollama ps"` |

## 시연 전에
- 젯슨을 켜고 위 "서버 상태"가 `ok:true`인지 확인. Funnel 주소는 바뀌지 않으므로 재부팅 뒤 다시 등록할 필요가 없습니다(v4.12부터).
- 폰 데이터(LTE)처럼 집 밖 인터넷에서 `https://hi-xavier.taild87456.ts.net/health`가 열리는지 한 번 확인.
