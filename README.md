# CABIN CARE

비행기 안에서 승객이 필요한 서비스를 미리 요청하고, 승무원이 그 요청을 실시간으로 받아 처리하는 시스템입니다. 처음에는 좌석에 붙은 QR 코드를 찍으면 열리는 웹 페이지 하나로 시작했고, 지금은 항공사 고객 앱(티켓 구매·예약 변경 → 그 티켓으로 기내 요청), 승무원 개인 로그인과 사원증, 손으로 기울이는 홀로그램 티켓, 집에 있는 젯슨 장비에서 돌아가는 AI 도우미, 그리고 운항편·승무원·회원·매출을 관리하는 **항공사 운영 페이지**까지 붙어 있습니다.

```
[승객]                                   [서버]                                [승무원]
 좌석 QR → 승객 웹(passenger-web) ─┐
                                   ├──▶ Supabase (DB · 실시간 · 로그인) ◀──▶ 승무원 앱(Flutter) / crew.html
 고객 앱(passenger_app, 티켓) ─────┘            ▲
        │  "커피 두 잔이랑 담요요"                │ AI 서버 주소(app_config)
        └──────▶ 젯슨 로컬 AI (Ollama + FastAPI, Tailscale Funnel 고정 주소)

[운영 관리자] 운영 페이지(admin-web, PC) ──▶ Supabase ── 운항편 편성 · 승무원 배치 · 결항·지연 · 회원 · 매출 · 직원(사번·사진)
```

이 저장소 하나에 승객 웹, 고객 앱, 승무원 앱, 두 앱이 함께 쓰는 공용 코드, 데이터베이스 SQL, 젯슨 AI 서버, 문서가 모두 들어 있습니다. 현재 버전은 **v4.12.0**이고(운영 페이지·고객 앱·승무원 앱 모두 4.x), 버전마다 무엇이 바뀌었는지는 [CHANGELOG.md](CHANGELOG.md)에 있습니다.

| 문서 | 내용 |
|---|---|
| [포트폴리오 정리](docs/PORTFOLIO.md) | 무엇을 왜 만들었고 어떤 문제를 어떻게 풀었는지 한눈에 |
| [개발 기록](docs/DEVELOPMENT_LOG.md) | 만드는 동안의 결정과 문제 해결을 시간 순서대로 자세히 |
| [개발 명세서](docs/SPEC.md) | 기능, 데이터 구조, 서버 규칙, 기능 스위치 |
| [UI·디자인 명세서](docs/UI_SPEC.md) | 색, 문구, 화면 구성의 기준 |
| [고객 앱 설계](docs/DESIGN_V3.md) · [젯슨 AI 설계](docs/DESIGN_V33.md) · [운영 페이지 설계](docs/DESIGN_V4.md) | v3.0·v3.3·v4를 시작하기 전에 정한 설계와 그 뒤의 결정 |
| [젯슨 세팅](ai-server/JETSON_SETUP.md) | 젯슨 AI 서버를 처음부터 다시 만드는 순서 |
| [아이폰 설치 안내](docs/IPHONE_INSTALL.md) | 무료 Apple ID로 실제 아이폰에 앱을 까는 방법 |

## 이 시스템이 요청을 구분하는 방법

먼저 세 가지 말을 구분해 두면 나머지 설명이 쉬워집니다.

- **편명**(예: `KE901`)은 매일 같은 번호로 다니는 노선 이름입니다. 오늘의 KE901과 내일의 KE901은 번호가 같습니다.
- **기체 번호**(예: `HL8250`)는 실제 비행기 한 대에 붙은 번호입니다. 좌석 QR에는 이 번호와 좌석 번호만 들어갑니다.
- **운항편**(예: `KE901-20261117`)은 편명과 출발일을 합친 것으로, "11월 17일에 출발하는 KE901"이라는 비행 하나를 뜻합니다. 모든 요청과 티켓은 운항편 단위로 묶입니다.

운항편은 미리 **예정**(고객 앱에서 티켓 판매 중) 상태로 등록해 두고, 승무원이 앱에서 같은 편명·출발일로 **비행 시작**을 누르면 **운항 중**이 됩니다. 요청은 두 길로 들어옵니다.

1. **좌석 QR(승객 웹)**: 웹은 기체 번호만 보내고, 서버가 그 기체에서 지금 운항 중인 운항편을 찾아 붙입니다.
2. **고객 앱 티켓**: 앱은 예약 번호를 보내고, 서버가 "로그인한 사람의 티켓인지, 운항 중인지"를 확인한 뒤 좌석과 이름을 티켓 값으로 채웁니다.

어느 길로 와도 같은 요청 한 줄이 되기 때문에, 승무원 앱은 둘을 같은 화면에서 똑같이 처리합니다(승객 이름은 개인정보라 승무원 화면에 보이지 않습니다).

## 폴더 구성

| 경로 | 내용 |
|---|---|
| **앱** | |
| `lib/`, `android/`, `ios/`, `pubspec.yaml` | 승무원 앱(Flutter, 갤럭시·아이폰) |
| `passenger_app/` | 고객 앱(Flutter): 회원, 항공편 찾기, 좌석(비즈니스·일반석 가격), 시연 결제, 내 티켓(지연·결항 표시, 예약 변경·취소, 지난 티켓 지우기, 결항 알림), 기내 서비스 요청, 홀로 티켓, AI 도우미 |
| `packages/cabin_core/` | 두 앱이 함께 쓰는 코드: 색·테마, 좌석 배치, 모델, 서비스·기내식·공항 목록, Supabase 설정, 기능 스위치 |
| `admin-web/` | 항공사 운영 페이지(React + TypeScript, Vite): 대시보드(매출 포함)·운항편·정기 스케줄·기체·승무원 스케줄·서비스 품목·직원(사번·사진)·회원·변경 기록·AI 사용량. `src/shared/`는 공용 패키지에서 내보낸 JSON(손으로 고치지 않음) |
| `passenger-web/` | 승객 웹(빌드 없이 올리는 HTML·JS·CSS). `index.html`·`app.js`·`style.css`·`i18n.js`(7개 언어)·`api.js`(서버)·`config.js`(서버 주소)·`flags.js`(기능 스위치, 자동 생성)·`crew.html`(승무원 웹 보드)·`qr.html`(좌석 QR 인쇄) |
| `config/types/*.json` | 시연 타입(기본·A·B·C·D)별 기능 스위치 값 |
| **서버** | |
| `supabase/schema.sql` | 데이터베이스의 최종 모습(테이블·트리거·함수·권한·실시간). 새 프로젝트에 한 번에 실행 |
| `supabase/migrations/` | 이미 쓰던 데이터베이스를 데이터를 지우지 않고 바꾸는 SQL(날짜 순서대로) |
| `supabase/reset.sql` | 데이터베이스를 통째로 지우는 SQL(구조를 새로 만들 때만) |
| `supabase/optional/` | 최종 시연 구성이 정해졌을 때만 실행하는 SQL |
| `ai-server/` | 젯슨 AI 서버(Python): `assistant.py`(지시문·출력 검증), `app.py`(API), `bench.py`(모델 비교), `test_api.py`(점검), `deploy.sh`·`publish_url.py`·`start_tunnel.sh`(배포·주소 등록·예비 터널), [`JETSON_SETUP.md`](ai-server/JETSON_SETUP.md) |
| **도구·테스트** | |
| `tool/smoke_test.dart` | 실제 서버 규칙 점검(요청·여러 물품·티켓·좌석 중복·남의 예약·승무원 명단 등) |
| `tool/use_type.dart` | 시연 타입 전환(승객 웹 `flags.js` 생성 + 검사) |
| `tool/create_crew_accounts.dart` | 승무원 시연 계정 crew01~crew05 만들기 |
| `tool/create_admin_account.dart` | 운영 관리자 시연 계정 admin01 만들기 |
| `tool/export_shared.dart` | 공용 패키지의 좌석 배치·공항·Supabase 공개 설정을 운영 페이지용 JSON으로 (`test/shared_export_test.dart`가 어긋나면 알려 줌) |
| `tool/export_catalog.dart` | 앱의 서비스·기내식 목록을 AI 서버용 `ai-server/catalog.json`으로 |
| `tool/make_icons.py` | 승무원 앱·고객 앱 아이콘 생성(Pillow) |
| `test/`, `passenger_app/test/` | 자동 테스트(`flutter test`) |
| **기타** | |
| `docs/` | 명세서, 개발 기록, 포트폴리오, 설계서 |
| `web-original/index.html` | 맨 처음 데모 화면. 디자인 기준으로 남겨 두고 수정하지 않음 |
| `legacy/ios-swiftui/` | Flutter 이전의 아이폰 전용 승무원 앱(보관용, v2 이후 구조 미지원) |
| `web/` | Flutter가 쓰는 웹 빌드 폴더. 승객 웹과는 관계없음 |

### 저장소에 올리지 않는 파일 (각자 만들어 둠)
| 파일 | 내용 | 만드는 방법 |
|---|---|---|
| `CREW_ACCOUNTS.local.md` | 승무원 계정 아이디·비밀번호 표 | `dart run tool/create_crew_accounts.dart` |
| `tool/.crew_accounts.json` | 위와 같은 정보(스크립트용) | 같은 스크립트 |
| `tool/.test_accounts.json` | 점검용 테스트 회원 비밀번호 | `dart run tool/smoke_test.dart`를 처음 실행할 때 |
| `ios/…/project.pbxproj`의 `DEVELOPMENT_TEAM` | 개인 Apple 팀 ID | Xcode에서 팀 선택(커밋하지 않음) |

---

## 0. 명령어는 어디서 실행하나요?

이 문서의 명령어는 모두 Mac의 **터미널**(응용 프로그램 → 유틸리티 → 터미널)에서, 반드시 **프로젝트 폴더 안에서** 실행합니다. 터미널을 새로 열면 먼저 이동하세요.

```bash
cd ~/cabin-care-crew
```

`ls`를 입력했을 때 `pubspec.yaml`, `lib`, `passenger-web`, `passenger_app`이 보이면 맞는 위치입니다. 고객 앱 명령처럼 "`passenger_app` 폴더에서"라고 적힌 것은 그 폴더로 한 번 더 들어가서(`cd passenger_app`) 실행합니다.

## 1. 처음부터 구축하기 (순서)

지금 코드에는 실제로 쓰고 있는 Supabase 프로젝트의 주소와 공개 키가 들어 있어서 그대로 실행하면 동작합니다. 아래는 **새 Supabase 프로젝트로 처음부터 다시 만들 때**의 순서입니다.

1. **프로젝트 만들기**: https://supabase.com 에서 New project(지역 Northeast Asia (Seoul)).
2. **구조 만들기**: 왼쪽 **SQL Editor → New query**에 `supabase/schema.sql` 전체를 붙여 넣고 **Run**. "RLS를 켤까요" 같은 경고가 뜨면 **Run and enable RLS**를 눌러도 됩니다(이미 켜져 있음).
3. **운영 관리자·노선**: `dart run tool/create_admin_account.dart`로 admin01을 만든 뒤 SQL Editor에서 `supabase/migrations/20261119_ops_flights.sql`을 실행합니다(명단에 넣고 시연 노선 7개를 넣음 — 노선의 기본 기체가 있어야 들어가므로, 새 프로젝트면 운영 페이지 `기체`에서 기체를 먼저 추가하고 `노선`을 만듭니다). 이어서 `supabase/migrations/20261119_crew_assign.sql`, `20261119_bookings_ops.sql`, `20261119_catalog_status.sql`, `20261120_ops_ui.sql`, `20261120_staff.sql`, `20261120_ticket_changes.sql`, `20261121_delete_flight.sql`, `20261121_members.sql`, `20261122_business_staff.sql`, `20261123_photo_empno.sql`도 차례로 실행합니다(앞 단계 SQL을 다시 실행했다면 그 뒤 단계 SQL도 차례로 다시 실행해야 함수가 최신이 됩니다). 그다음 운영 페이지 `운항편 → 정기 스케줄로 만들기`로 운항편을 만듭니다.
4. **이메일 인증 끄기**: Authentication → Sign In / Providers → Email에서 **Confirm email**을 끕니다. 켜 두면 가입마다 인증 메일이 필요해 시연과 점검이 막힙니다.
5. **키 넣기**: Project Settings → API Keys에서 Project URL과 `sb_publishable_…` 공개 키를 복사해 `passenger-web/config.js`와 `packages/cabin_core/lib/config.dart`에 넣습니다. `service_role`·`secret` 키는 모든 권한을 가진 키라 절대 코드에 넣지 않습니다.
6. **점검 + 테스트 회원**: `dart run tool/smoke_test.dart` (처음 실행할 때 테스트 회원이 만들어짐). 끝에 `모두 통과`가 나오면 서버 규칙이 제대로 들어간 것입니다.
7. **승무원 계정**: `dart run tool/create_crew_accounts.dart`로 crew01~crew05를 만든 뒤, SQL Editor에서 `supabase/migrations/20261118_crew_profiles.sql`을 실행해 명단에 넣습니다(여러 번 실행해도 안전). 이름은 Table Editor → `crew_profiles` → `display_name`에서 바꿉니다.
8. **앱·웹 실행**: 아래 2~4장.
9. **AI(선택)**: [ai-server/JETSON_SETUP.md](ai-server/JETSON_SETUP.md) 순서대로 젯슨을 세팅하고, `python3 ai-server/publish_url.py`로 AI 서버 주소를 등록합니다.

**이미 쓰던 데이터베이스를 바꿀 때**는 `schema.sql`이 아니라 `supabase/migrations/`의 파일을 날짜 순서대로 실행합니다. `schema.sql`은 "없으면 만든다" 방식이라 이미 있는 테이블에 새 칸을 넣어 주지 않습니다. 남길 데이터가 없을 때만 `reset.sql`로 모두 지운 뒤 `schema.sql`을 실행해도 됩니다(되돌릴 수 없음).

무료 플랜은 7일 동안 아무도 쓰지 않으면 일시 정지됩니다. 오랜만에 쓰거나 시연을 앞두고 있다면 대시보드에서 확인하고, 정지되어 있으면 **Restore**를 누릅니다. 운항편이 모자라면 운영 페이지에서 `정기 스케줄로 만들기`를 합니다.

## 2. 승객 웹 (좌석 QR)

### 내 Mac에서 실행하기

아래 명령어로 내 Mac에 작은 웹 서버를 켭니다. 끄려면 그 터미널에서 `Ctrl + C`.

```bash
python3 -m http.server 5173 --directory passenger-web
```

- 승객 화면: http://localhost:5173/?tail=HL8250&seat=45A (승무원 앱에서 기체 `HL8250`으로 비행을 시작해야 요청 가능)
- 승무원 웹 보드: http://localhost:5173/crew.html?tail=HL8250

**같은 Wi-Fi의 휴대폰**에서는 `localhost` 대신 Mac의 IP(`ipconfig getifaddr en0`)를 넣습니다. 예: `http://192.168.50.98:5173/?tail=HL8250&seat=45A`. 처음 실행할 때 Mac에서 "들어오는 연결을 허용할까요?"가 뜨면 허용합니다. `config.js`의 Supabase 주소가 비어 있으면 서버 없이 같은 브라우저 탭끼리만 공유되는 **로컬 시연 모드**로 동작합니다.

`passenger-web`의 CSS나 자바스크립트를 고쳤다면 그 파일을 부르는 `index.html`(승무원 보드는 `crew.html`)의 `?v=N` 숫자를 하나 올립니다. 브라우저가 예전 파일을 저장해 두고 다시 쓰기 때문에, 올리지 않으면 새 HTML과 예전 자바스크립트가 섞여 이상하게 동작합니다. 실제로 두 번 이 문제를 겪었습니다.

### Netlify에 배포하기

https://app.netlify.com/drop 에 `passenger-web` 폴더를 통째로 끌어다 놓으면 주소가 생깁니다. 이미 만든 사이트를 새 버전으로 바꾸려면 그 사이트의 Deploys 화면에 폴더를 끌어다 놓습니다. 지금 사이트(https://cabincare-inha-hihihi.netlify.app)에는 **아직 v1 웹**이 올라가 있습니다. 내부 테스트를 마친 뒤 올릴 예정이고, 그 전까지 이 사이트로는 새 데이터베이스에 요청을 보낼 수 없습니다.

### 좌석 QR 만들기

좌석 QR에는 기체 번호와 좌석 번호만 들어가서(`https://<사이트 주소>/?tail=HL8250&seat=45A`), 비행기에 한 번 붙이면 매일 다른 편명으로 운항해도 그대로 씁니다. `https://<사이트 주소>/qr.html`에서 기체 번호와 좌석 범위를 넣고 **인쇄하기**를 누르면 A4 한 장에 12장씩 나옵니다. 내 Mac 주소(`localhost`)로 만든 QR은 다른 휴대폰에서 열리지 않으니, 실제로 붙일 QR은 배포한 주소로 만듭니다.

## 3. 승무원 앱 (Flutter)

### 할 수 있는 것

설정 화면에서 기체 번호, 편명, 출발일을 넣고 **비행 시작**을 누릅니다. 스케줄에 있는 운항편이면 `예정된 운항편 · ICN→NRT 09:00`처럼 보이고, 시작하면 운항 중이 됩니다. 같은 운항편을 다른 승무원이 먼저 시작했다면 그 비행에 함께 들어가고, 그 기체가 다른 운항편에 연결되어 있으면 "그 비행을 종료하고 새로 시작할까요?"라고 묻습니다.

요청 보드는 접수됨·준비 중·완료 세 탭입니다. 카드에는 좌석, 항목과 수량(여러 가지면 `📋 요청 3가지` 아래 한 줄씩), 기내식 메뉴, 메모, 기다린 시간, 담당자가 나옵니다(티켓 요청도 QR 요청과 같은 모양이고 승객 이름은 보이지 않습니다). 새 요청은 진동·알림과 금색 테두리 NEW로, 5분·10분 대기는 다시 알림, 10분 넘게 끝나지 않으면 주황색으로 강조합니다. 완료 뒤 5초 동안 되돌리기, 두 승무원이 동시에 누르면 먼저 누른 쪽만 반영, 승객이 취소하면 카드가 사라지며 안내합니다. 담당 구역(예: 20~29열)을 정하면 그 구역만 보이고, 배치 현황 화면에서 승무원별 구역을 볼 수 있습니다.

**승무원 로그인 구성**(시연 타입 C·D)에서는 앱을 열면 로그인 화면이 나오고, 운영 페이지 `직원 목록`에 있는 승무원 계정으로 로그인해야 쓸 수 있습니다. 이 구성에서는:
- 운항편과 담당 구역이 운영 페이지의 **편성대로 자동 연결**되고, 비행 시작·종료는 그 편의 사무장이 합니다. 배치가 없으면 `배치된 운항편이 없습니다`가 나오고, 계정을 바꾸면 이전 계정의 편·구역은 지워집니다.
- 설정 맨 위에 **사원증**(운영 페이지에서 올린 증명사진·이름·직급·사번·QR)이 있고, 손가락으로 끌면 기울며 광택이 움직입니다. 사원증의 **[내 비행 일정]**에서 배치된 편과 함께 비행하는 팀원(사진·구역)을 봅니다.
- 담당 구역 배치 현황은 그 편에 배치된 승무원 전부와 `● 접속 중 / 앱 꺼짐`을 보여 줍니다.
- 담당자 이름은 계정에 등록된 이름으로만 나옵니다.

### 실행하기

처음 한 번은 라이브러리를 받습니다.

```bash
flutter pub get
```

연결된 휴대폰이나 시뮬레이터에 설치·실행합니다. 시연 타입을 고르려면 뒤에 `--dart-define-from-file=config/types/typeC.json`처럼 붙입니다(5장).

```bash
flutter run
```

#### 갤럭시 실제 기기

1. 설정 → 휴대전화 정보 → 소프트웨어 정보에서 **빌드번호를 7번** 누르면 개발자 옵션이 생기고, 거기서 **USB 디버깅**을 켭니다.
2. Mac에서는 Android Studio의 SDK Manager에서 **Android SDK Command-line Tools**를 설치하고 `flutter doctor --android-licenses`로 약관에 동의합니다.
3. USB로 연결해 "USB 디버깅을 허용할까요?"에 허용한 뒤 `flutter run`.

삼성 휴대폰에 보안 폴더가 있으면 `flutter run` 설치가 실패할 수 있습니다(보안 폴더가 휴대폰 안에 사용자를 하나 더 만들어 두기 때문). 그럴 때는 앱 파일을 만든 뒤 기본 사용자에게만 설치합니다. `adb`는 PATH에 없어서 전체 경로를 씁니다.

```bash
flutter build apk --debug
```

```bash
~/Library/Android/sdk/platform-tools/adb install -r --user 0 build/app/outputs/flutter-apk/app-debug.apk
```

빌드가 끝나면 메모리를 아끼기 위해 Gradle을 정리합니다(`cd android && ./gradlew --stop`). 빌드를 중간에 강제로 멈추면 NDK 다운로드가 깨질 수 있으니 기다립니다.

#### 아이폰 시뮬레이터 (Mac)

Xcode 27부터 시뮬레이터 앱 이름이 `DeviceHub`로 바뀌었습니다.

```bash
xcrun simctl boot "iPhone 18 Pro"
```

```bash
open -a DeviceHub
```

```bash
flutter run
```

끝낼 때는 `flutter run` 터미널에서 `q`, 시뮬레이터까지 끄려면 `xcrun simctl shutdown all`.

#### 아이폰 실제 기기 (무료 Apple ID)

[docs/IPHONE_INSTALL.md](docs/IPHONE_INSTALL.md)에 정리했습니다. 무료 계정으로 설치한 앱은 7일이 지나면 다시 설치해야 합니다.

## 4. 고객 앱 (Flutter, `passenger_app/`)

회원 가입·로그인 → 항공편 찾기(출발·도착·날짜) → 좌석 선택(팔린 좌석은 회색, 1~6열 비즈니스는 가격이 다름) → 결제(시연용, 카드 정보 없음) → 탑승권 화면 → 운항 중이 되면 **기내 서비스 요청**과 내 요청 상태. 언어는 7개(한국어·English·日本語·中文·Français·Deutsch·Español).
- 내 티켓: 지연이면 `지연 30분`과 원래 출발 시각(취소선), 결항은 빨간 테두리, 2시간 안 출발은 파란 테두리.
- 출발 전에는 **같은 출발·도착 공항의 다른 날짜·시간·편명으로 예약 변경**(같은 좌석 등급끼리, 예약번호 그대로), 결항이면 다른 편으로 변경하거나 취소.
- 결항되면 앱 안 안내창·휴대폰 알림(앱이 켜져 있거나 뒤에 있을 때). 앱이 완전히 꺼져 있을 때 오는 푸시는 아직 없음(FCM, 배포 단계).
- 취소·지난 티켓은 왼쪽으로 밀어 목록에서 지움(서버 기록은 남음). 비즈니스석 탑승권은 검은 가죽·금박 디자인.
 시연 타입에 따라 탑승권이 **홀로 티켓**(손가락으로 끌면 끈 반대쪽이 들리며 빛이 흐름)으로 바뀌고, 기내 서비스 화면에 **💬 AI에게 말로 요청하기**가 생깁니다.

`passenger_app` 폴더에서 실행합니다.

```bash
cd passenger_app && flutter pub get
```

```bash
flutter run --dart-define-from-file=../config/types/typeD.json
```

갤럭시 설치는 승무원 앱과 같은 방법(`flutter build apk --debug --dart-define-from-file=../config/types/typeD.json` → `adb install -r --user 0 build/app/outputs/flutter-apk/app-debug.apk`)입니다. 아이폰 시뮬레이터는 키보드 입력을 자동화하기 어려워서, 개발 중 확인은 **웹으로 빌드해 브라우저에서** 했습니다(`flutter build web --dart-define-from-file=../config/types/typeA.json` 후 `python3 -m http.server 5175 --directory build/web`, 브라우저 폭을 폰 크기로).

## 5. 시연 타입 (기능 스위치)

기능별로 브랜치를 나누지 않고, 코드는 하나로 두고 **타입 파일**로 켤 기능을 고릅니다. 자세한 규칙은 [SPEC 9장](docs/SPEC.md).

| 타입 | AI 도우미 | 홀로 티켓 | 승무원 로그인 | 운항편 직접 입력 |
|---|---|---|---|---|
| 기본(`base.json`) | | | | |
| A | ● | | | |
| B | | ● | | |
| C | | | ● | |
| D | ● | ● | ● | |

- 승무원 로그인이 켜진 구성(C·D)은 운영 페이지의 **승무원 편성**대로 운항편·구역이 자동으로 잡힙니다. 비상시 직접 입력하려면 `FEATURE_MANUAL_FLIGHT`를 `"true"`로 바꿔 빌드합니다.

- 앱: `--dart-define-from-file=config/types/typeC.json`(고객 앱은 `../config/types/…`)을 붙여 실행·빌드. 파일 없이 실행하면 기본 구성.
- 승객 웹: `dart run tool/use_type.dart typeC` → `passenger-web/flags.js`가 바뀝니다(저장소에는 항상 `base`로 둠).
- 지금 구성은 승무원 앱 설정 맨 아래 `구성: 타입 C · …`에서 확인할 수 있습니다.
- 타입 조합을 바꾸려면 `config/types/*.json`의 `"true"`/`"false"`만 고칩니다. 새 타입은 파일을 복사해 이름과 `BUILD_TYPE`을 바꾸면 됩니다.

## 6. 젯슨 로컬 AI (v3.3)

집의 Jetson AGX Xavier에서 Ollama(모델 Qwen2.5 7B)와 FastAPI 서버(`ai-server/app.py`)가 Docker로 돌고, **Tailscale Funnel 고정 주소**(`https://hi-xavier.taild87456.ts.net`)로 밖에서 HTTPS로 접속합니다. 이 주소는 재부팅해도 바뀌지 않고, Tailscale에 가입하지 않은 사람도 열 수 있습니다. 앱은 AI 서버 주소를 Supabase `app_config.ai_url`에서 읽기 때문에, 주소를 바꿔도 앱을 다시 빌드하지 않습니다. 처음 세팅은 [ai-server/JETSON_SETUP.md](ai-server/JETSON_SETUP.md)에 있고, 평소에 쓰는 명령은 이렇습니다.

| 할 일 | 명령 |
|---|---|
| AI 지시문 바로 시험 | `sh ai-server/dev.sh` → 브라우저 AI 시험 화면 `http://localhost:8790/playground` (폰 모양 승객 화면 + 개발 패널, 'DB 없이' 가상 KE901, 모델은 젯슨) |
| AI 공개 주소 | `https://ai.dejavahi.com`(고객 앱용)·`https://ai-demo.dejavahi.com`(시연용) — Cloudflare 고정 터널 `sh ai-server/cf_tunnel.sh`, 등록 `python3 ai-server/publish_url.py` |
| AI 서버 코드 배포 | `sh ai-server/deploy.sh --all` (고객 앱용 :8787 + QR 웹 시연용 :8788, 한쪽만이면 옵션 없이·`--demo`, 확인은 `/health`의 `supabase`) |
| 고정 주소를 앱에 알려 주기 (처음 한 번, 주소를 바꿨을 때만) | `python3 ai-server/publish_url.py` |
| (예비) Cloudflare 임시 터널을 띄우고 그 주소 등록 | `sh ai-server/start_tunnel.sh` → `python3 ai-server/publish_url.py --cloudflare` |
| AI 끄기(앱의 AI 버튼만 비활성) | `python3 ai-server/publish_url.py --off` |
| 서버 점검 | `python3 ai-server/test_api.py` |
| 집 밖(카페 등)에서 젯슨 접속 | `ssh hi_xavier@hi-xavier` (Tailscale, [JETSON_SETUP 8장](ai-server/JETSON_SETUP.md)) — 위 명령들도 집 밖이면 자동으로 이 이름을 씀 |

AI는 요청 "후보"만 만들고, 실제 요청은 승객이 확인 버튼을 눌러야 갑니다. 젯슨이 꺼져 있으면 AI 버튼만 "현재 이용할 수 없습니다"로 바뀌고 나머지는 그대로 동작합니다.

## 6.5 항공사 운영 페이지 (v4, `admin-web/`)

운영 관리자가 PC에서 운항편을 편성하고 승무원·회원을 관리하는 웹입니다(화면: UI_SPEC 6장, 설계: [DESIGN_V4](docs/DESIGN_V4.md)). 모든 화면 위에 `←` 뒤로·`↻ 새로고침`이 있고, 메뉴는 이렇게 묶여 있습니다.

| 묶음 | 화면 |
|---|---|
| 대시보드 | 오늘 운항·요청·확인할 것, **매출**(누적·기간·좌석 등급별) |
| 운항 관리 | **운항편**(시간순·왕복 묶기, 줄을 누르면 상세: 예약·좌석 배치도·명단·승무원·지연·결항·삭제), **정기 스케줄**(일반석·비즈니스석 가격, 기간), **기체** |
| 승무원 | **승무원 스케줄**(간트, 막대를 누르면 운항편 상세) |
| 기내 서비스 | **서비스 품목 현황**(품절·제공 중단) |
| 관리 | **직원 목록**(계정 추가·잠금·비밀번호, 상세에서 사번·증명사진·비행 기록·요청 처리 성과), **회원 목록**(고객 앱 회원, 상세에서 예약·요청 내역), **변경 기록** |
 배포(Netlify)는 최종 시연 타입을 정할 때 합니다. 로그인하면 대시보드가 먼저 열립니다. 승무원 앱(로그인 구성)은 여기서 편성한 대로 자동 연결되고, 비행 시작·종료는 그 편의 사무장이 합니다.

처음 한 번 (Mac 터미널, `admin-web` 폴더):

```bash
npm install
```

실행 (같은 폴더) → 브라우저에서 `http://localhost:5180`, 아이디 `admin01`(비밀번호는 `ADMIN_ACCOUNTS.local.md`):

```bash
npm run dev
```

- 테스트·타입 검사: `npm test` / `npm run typecheck`, 배포용 빌드: `npm run build` → `dist/`를 Netlify에 올림(`public/_redirects`가 주소 새로고침을 처리)
- 공용 패키지의 좌석 배치·공항을 바꾸면 프로젝트 폴더에서 `dart run tool/export_shared.dart`
- 좌석 QR 버튼은 `VITE_PASSENGER_WEB_URL`(기본 `http://localhost:5173`)의 `qr.html`을 엽니다

## 7. 점검과 테스트

| 무엇을 | 명령 (프로젝트 폴더) | 기대 결과 |
|---|---|---|
| 승무원 앱·공용 코드 | `flutter analyze` / `flutter test` | 오류 없음 / 모두 통과 |
| 고객 앱 | `cd passenger_app && flutter analyze && flutter test` | 오류 없음 / 모두 통과 |
| 특정 타입으로 빌드한 값 | `flutter test --dart-define-from-file=config/types/typeC.json test/feature_flags_test.dart` | 통과 |
| 운영 페이지 | `cd admin-web && npm test && npm run typecheck` | 모두 통과 / 오류 없음 |
| 실제 서버 규칙 | `dart run tool/smoke_test.dart` | `모두 통과` (테스트 기체 `HLTEST`·편명 `ZZ…`만 사용, 만든 요청·임시편은 지움. 운영 관리자 점검은 `tool/.admin_accounts.json`이 있을 때) |
| AI 서버 | `python3 ai-server/test_api.py` | `모두 통과` (같은 회원으로 1분 안에 두 번 돌리면 횟수 제한에 걸림) |
| AI 모델 정답률 | [JETSON_SETUP 6장](ai-server/JETSON_SETUP.md) | 14/14 (품절 상황 포함) |
| AI 출력 검증 코드 | `python3 ai-server/test_assistant.py` (모델·네트워크 없이) | 모두 통과 |

수동으로 확인할 때는 실제 값과 섞이지 않게 기체 `HLTEST`, 편명 `ZZ901`·`ZZ801`처럼 테스트용 값을 씁니다. 시연용 노선(KE…)으로 비행을 시작했다가 종료하면 그날 그 운항편은 더 이상 팔 수 없게 되니 주의합니다.

## 8. 시연 순서

**좌석 QR(승객 웹)**
1. 승무원 앱 설정에서 기체(`HL8250`), 편명(`KE901`), 출발일을 넣고 **비행 시작**.
2. 승객 휴대폰으로 `https://<웹 주소>/?tail=HL8250&seat=45A`를 열어 음료·담요 등을 담아 보냅니다.
3. 승무원 앱에 바로 알림 → "확인·준비 시작" → "완료"를 누르면 승객 화면의 상태도 바뀝니다.

**고객 앱(티켓)**
1. 고객 앱에서 가입 → 항공편 찾기 → 좌석 → 결제(시연) → 탑승권.
2. 승무원 앱에서 그 항공편의 기체·편명·날짜로 **비행 시작** → 고객 앱 티켓이 "운항 중"으로 바뀌고 기내 서비스 요청이 열립니다.
3. 요청을 보내거나(타입 A·D면) `💬 AI에게 말로 요청하기`로 "콜라 두 개랑 베개 하나요"처럼 말합니다. 승무원 앱에 그 좌석의 카드가 들어옵니다.

## 9. 이전 SwiftUI 앱

`legacy/ios-swiftui/`에는 Flutter로 옮기기 전에 만든 아이폰 전용 승무원 앱이 있습니다. 외부 라이브러리 없이 서버 통신과 실시간 기능을 직접 구현한 버전으로, v1.1.0 이후 기능과 v2 운항편 구조는 지원하지 않습니다.

## 보안에 대해

과제 시연용 설정이라 권한을 일부만 조였습니다.

- 승객이 바꿀 수 있는 요청 칸은 상태와 담당자뿐이고, 운항편·예약·설정은 서버 함수로만 바꿉니다.
- 고객 앱 예약은 **본인 것만** 보이고, 같은 좌석은 두 번 팔리지 않으며, 티켓 요청의 좌석·이름은 서버가 예약에서 채웁니다.
- 승무원 명단에 있는 계정만 승무원 앱에 로그인할 수 있고(로그인 구성일 때), AI 서버 주소는 승무원 계정만 바꿀 수 있습니다.
- 운영 페이지 기능(편성·결항·회원·직원·매출)은 운영 관리자 명단에 있는 계정만 서버 함수로 쓸 수 있고, 바뀐 내용은 변경 기록에 남습니다.
- 승무원 증명사진은 비공개 Storage 보관함(`crew-photos`)에 두고, 운영 관리자만 올리며 운영 관리자·승무원만 1시간짜리 주소로 봅니다.
- AI 서버는 로그인한 회원만, 1분 10회, 메시지 500자로 제한하고, AI 출력은 서비스 목록과 대조합니다.
- **아직 열려 있는 것**: 로그인이 없는 구성(기본·A·B)도 같은 DB를 쓰기 때문에 요청 상태 변경과 비행 시작은 누구나 할 수 있습니다. 최종 시연이 로그인 구성으로 정해지면 `supabase/optional/crew_only.sql`로 요청 상태 변경을 승무원만 하게 조일 수 있습니다.
- 앱에는 Supabase 공개 키만 들어 있고, secret 키는 어디에도 쓰지 않습니다.
