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

## 6. 점검
- 모델 정답률·속도(질문 12개, 젯슨에서 실행):
```bash
scp ai-server/assistant.py ai-server/bench.py ai-server/catalog.json hi_xavier@192.168.50.2:~/cabin-ai/ && ssh hi_xavier@192.168.50.2 "cd ~/cabin-ai && python3 bench.py qwen2.5:7b"
```
- API 서버(로그인·횟수 제한·요청 해석·남의 티켓 차단, 9개). `tool/.test_accounts.json`의 테스트 회원이 필요합니다(먼저 `dart run tool/smoke_test.dart`를 한 번 실행하면 만들어짐).
```bash
python3 ai-server/test_api.py
```

## 7. 밖에서 접속: 터널 + 주소 등록
```bash
sh ai-server/start_tunnel.sh
```
```bash
python3 ai-server/publish_url.py
```
`publish_url.py`는 승무원 계정 crew01(`tool/.crew_accounts.json`)로 로그인해 Supabase `app_config.ai_url`에 주소를 넣습니다. 앱은 이 값을 읽으므로 다시 빌드할 필요가 없습니다. 바깥 주소로 점검하려면 `python3 ai-server/test_api.py https://….trycloudflare.com`.

## 자주 쓰는 확인
| 하고 싶은 것 | 명령 |
|---|---|
| 서버 상태 | `ssh hi_xavier@192.168.50.2 "docker ps; curl -s localhost:8787/health"` |
| AI 서버 로그 | `ssh hi_xavier@192.168.50.2 "docker logs --tail 50 cabin-ai"` |
| 지금 터널 주소 | `ssh hi_xavier@192.168.50.2 "docker logs cabin-tunnel 2>&1 \| grep -o 'https://[a-z0-9-]*.trycloudflare.com' \| tail -1"` |
| AI 끄기(앱 버튼만 비활성) | `python3 ai-server/publish_url.py --off` |
| 메모리에 올라간 모델 | `ssh hi_xavier@192.168.50.2 "ollama ps"` |

## 시연 전에
- 젯슨을 켜고 위 "서버 상태"가 `ok:true`인지, `python3 ai-server/publish_url.py`로 주소를 다시 등록했는지 확인.
- 주소가 바뀌지 않게 하려면 Tailscale Funnel(무료 계정 필요)이나 Cloudflare 이름 있는 터널(도메인 필요)로 바꿀 수 있습니다(설계서 5장). 앱은 `app_config.ai_url`만 읽으므로 앱은 그대로입니다.
