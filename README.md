# CABIN CARE

기내에서 승객이 좌석의 QR 코드로 승무원에게 서비스를 요청하는 시스템입니다. 이 저장소 하나에 **승객 웹, 백엔드(Supabase) 스키마, 승무원 앱(Flutter, 갤럭시·아이폰 공용)**, 디자인 원본과 문서가 모두 들어 있습니다.

```
[승객 폰: QR → 웹]  ──요청──▶  [Supabase (DB + 실시간)]  ──실시간──▶  [승무원: Flutter 앱 / crew.html]
                    ◀──────────── 상태 변경 (접수됨 → 준비 중 → 완료) ────────────
```

- 현재 버전: **v2.0.1** — 변경 이력 [CHANGELOG.md](CHANGELOG.md)
- 문서: [포트폴리오 요약](docs/PORTFOLIO.md) · [개발 명세서](docs/SPEC.md) · [UI·디자인 명세서](docs/UI_SPEC.md) · [개발 과정·문제 해결 기록](docs/DEVELOPMENT_LOG.md) · [아이폰 설치](docs/IPHONE_INSTALL.md)

## 폴더 구성
| 경로 | 내용 |
|---|---|
| `lib/`, `android/`, `ios/`, `pubspec.yaml` | **승무원 앱** (Flutter) |
| `passenger-web/index.html`, `app.js`, `style.css` | **승객 웹** (빌드 도구 없음) |
| `passenger-web/crew.html` | 승무원 웹 보드 (테스트·시연 백업용) |
| `passenger-web/api.js` | 웹 데이터 계층 (Supabase 또는 로컬 시연 모드) |
| `passenger-web/config.js` | 웹의 Supabase 주소·공개 키 |
| `passenger-web/img/` | 기내식 사진 |
| `supabase/schema.sql` | DB 테이블, 권한(RLS), 실시간 설정 |
| `web-original/index.html` | 최초 Netlify 데모 원본 (디자인 기준, 수정하지 않음) |
| `legacy/ios-swiftui/` | 이전 SwiftUI 승무원 앱 (보관용) |
| `docs/` | 명세서, 개발 기록, 앱 아이콘 원본 |
| `tool/smoke_test.dart` | 서버 연결 점검 스크립트 |
| `tool/make_icons.py` | 앱·알림 아이콘 생성 (`python3 tool/make_icons.py`, Pillow 필요) |
| `web/` | Flutter 자체의 웹 빌드용 폴더 (승객 웹 아님) |

---

## 0. 명령어는 어디서 실행하나요?
이 문서의 명령어는 모두 **터미널**(Mac: 응용 프로그램 → 유틸리티 → 터미널)에서, **프로젝트 폴더 안에서** 실행합니다. 터미널을 열 때마다 먼저 프로젝트 폴더로 이동하세요.
```bash
cd ~/cabin-care-crew
```
`pubspec.yaml`이 있는 이 폴더가 기준입니다(`ls`를 쳐서 `pubspec.yaml`, `lib`, `passenger-web`이 보이면 맞는 위치). `flutter …`, `python3 -m http.server …`, `adb …` 모두 여기서 실행합니다.

## 1. Supabase 준비 (처음 한 번)
지금 코드에는 이미 쓰고 있는 Supabase 프로젝트 주소·공개 키가 들어 있어 바로 동작합니다. 새 프로젝트로 옮길 때만 아래를 합니다.

1. https://supabase.com 에서 **New project** (지역: Northeast Asia (Seoul))
2. 왼쪽 **SQL Editor** → New query → `supabase/schema.sql` 전체 붙여넣기 → **Run** (여러 번 실행해도 안전)
   - 이미 쓰던 프로젝트의 구조를 새로 바꿀 때(기존 데이터가 필요 없을 때): `supabase/reset.sql` → `supabase/schema.sql` 순서로 실행 (모든 데이터가 지워짐). `schema.sql`은 '없으면 만든다' 방식이라 이미 있는 테이블은 바꾸지 않기 때문
3. **Project Settings → API Keys** 에서 Project URL 과 `sb_publishable_...`(또는 `anon public`) 키 복사 — ⚠️ `service_role`/`secret` 키는 절대 넣지 않기
4. 두 곳에 붙여넣기: `passenger-web/config.js`, `lib/config.dart`

> 무료 플랜은 7일 동안 사용이 없으면 일시 정지됩니다. 시연 전날 대시보드에서 확인하고, 정지됐으면 **Restore**.

## 2. 승객 웹
### 로컬 실행
```bash
python3 -m http.server 5173 --directory passenger-web
```
- 승객: http://localhost:5173/?tail=HL8250&seat=45A (승무원 앱에서 HL8250으로 비행을 시작해야 요청 가능)
- 승무원 웹 보드: http://localhost:5173/crew.html?tail=HL8250
- **같은 Wi-Fi의 휴대폰**에서: `http://<Mac IP>:5173/?tail=HL8250&seat=45A` (Mac IP 확인: `ipconfig getifaddr en0`, 처음 실행 때 Mac의 '들어오는 연결 허용'에 허용)
- `config.js`가 비어 있으면 **로컬 시연 모드**(같은 브라우저의 탭끼리만 공유)
- `passenger-web`의 CSS·JS를 고치면 `index.html`의 `?v=N` 숫자를 올립니다 (예전 파일이 캐시돼 섞이는 것 방지)

### 배포 (Netlify, 무료)
https://app.netlify.com/drop 에 `passenger-web` 폴더를 끌어다 놓기 (기존 사이트면 사이트 → Deploys 에 끌어다 놓기)

### 좌석 QR 만들기
좌석 QR에는 **기체 번호와 좌석**만 들어갑니다. 비행기에 한 번 붙이면 매일 다른 편명으로 운항해도 그대로 씁니다(오늘의 편명은 승무원 앱의 '비행 시작'으로 연결).
```
https://<사이트 주소>/?tail=HL8250&seat=45A
```
여러 좌석은 **`https://<사이트 주소>/qr.html`** 을 열어 한 번에 만듭니다(배포 후엔 사이트 주소가 자동으로 채워짐).
1. 기체 번호 입력 (예: `HL8250`)
2. 좌석 범위 선택 — `시연용 기내 배치 전체`(앱 배치 현황과 같은 416석) / `열 범위 + 좌석 문자`(예: `20-29`, `ABCDEFGHJK`) / `좌석 직접 입력`(예: `24A, 31C`)
3. **인쇄하기** → A4 한 장에 12장, 점선을 따라 자르기
- 로컬 주소(`localhost`)로 만든 QR은 다른 휴대폰에서 열리지 않으니 배포한 주소로 만듭니다.

## 3. 승무원 앱 (Flutter)
### 기능
| 기능 | 설명 |
|---|---|
| 요청 보드 | 연결된 운항편(편명 + 출발일)의 요청을 실시간 표시. 접수됨 / 준비 중 / 완료 탭 |
| 요청 카드 | 좌석, 상태, 요청 항목·수량, 기내식 메뉴, 승객 메모, 경과 시간, 담당자, `⋯` 상세 보기 |
| 상태 변경 | 확인·준비 시작 → 완료(5초간 되돌리기) / 되돌리기, 완료는 상세 보기에서 확인 후 다시 열기. 동시에 누르면 먼저 누른 쪽만 반영 |
| 새 요청 알림 | 진동 + 알림 배너·소리 + 카드 금색 강조(NEW, 확인할 때까지) |
| 대기 알림 | 접수된 채 5분·10분이 지나면 다시 알림 |
| 지연 강조 | 10분 넘게 끝나지 않은 요청은 주황색 ⏰ |
| 승객 취소 | 승객이 취소하면 카드가 사라지고 안내 |
| 담당 구역 | 시작·끝 열 범위의 요청만 표시. 다른 승무원 구역과 겹치면 경고 |
| 담당 구역 배치 현황 | 좌석 배치도에 승무원별 구역 색, 구역별 완료·진행 건수 |
| 비행 시작·종료 | 기체 번호·편명·출발일로 운항편(예: `KE901-20261112`)을 시작하면 그 기체의 좌석 QR 요청이 연결됨. 같은 운항편으로 시작한 승무원끼리 함께 받음 |
| 연결 관리 | 🟢 연결됨 / 🟡 연결 중 / 🔴 연결 끊김, 끊기면 3초 후 자동 재연결 + 목록 재조회 |
| 설정 | 기체 번호·편명·출발일·비행 시작/종료, 승무원 이름, 담당 구역, 알림음, 화면 꺼짐 방지, 완료 목록 비우기 |

### 코드 구조
```
lib/
├── main.dart                     앱 시작, 생명주기(복귀 시 재조회)
├── config.dart                   Supabase 주소·공개 키
├── theme.dart                    색상(남색·골드)·버튼 스타일
├── models/
│   ├── cabin_request.dart        요청 데이터, 상태(enum)
│   └── cabin_layout.dart         배치 현황용 좌석 배치(시연용)
├── services/
│   ├── request_repository.dart   Supabase REST + Realtime + Presence(승무원 구역 공유)
│   └── alerts.dart               알림·진동
├── state/request_store.dart      목록·연결·설정·대기 알림 상태 (ChangeNotifier)
├── screens/                      요청 보드, 설정, 담당 구역 배치 현황
└── widgets/                      요청 카드(상세 보기), 연결 배지
```

### 개발 환경 (현재 사용 중인 버전)
Flutter 3.47.9, Android SDK 37 / NDK 28.2, Xcode 27.2. 자세한 설정과 빌드 문제 해결은 [개발 기록 2부 3.1](docs/DEVELOPMENT_LOG.md).

### 실행
```bash
flutter pub get
```
```bash
flutter run
```
- 서버 점검: `dart run tool/smoke_test.dart` (테스트 요청을 넣고 지움)
- 갤럭시에서 `flutter run` 설치가 실패하면(삼성 보안 폴더 등 추가 사용자):
```bash
flutter build apk --debug
```
```bash
adb install -r --user 0 build/app/outputs/flutter-apk/app-debug.apk
```

#### 갤럭시 실기기 (Mac 또는 Windows)
1. 폰: 설정 → 휴대전화 정보 → 소프트웨어 정보 → **빌드번호 7번 탭** → 개발자 옵션 → **USB 디버깅** 켜기
2. PC: Android Studio → SDK Manager → **Android SDK Command-line Tools** 설치 → `flutter doctor --android-licenses`
3. USB 연결 → 폰에서 디버깅 허용 → `flutter run`

#### iPhone 시뮬레이터 (Mac)
Xcode 27+ 와 iOS 시뮬레이터 필요. **Xcode 27부터 `Simulator` 앱이 `DeviceHub`로 바뀌어** `open -a Simulator`는 동작하지 않습니다. 프로젝트 폴더에서:
```bash
xcrun simctl boot "iPhone 18 Pro"
```
```bash
open -a DeviceHub
```
```bash
flutter run
```
- 기기 선택에서 iPhone 18 Pro 선택. 끝낼 때는 터미널에서 `q`, 시뮬레이터 끄기는 `xcrun simctl shutdown all`
- Xcode에서 위쪽 기기 선택을 `iPhone 18 Pro`로 두고 ▶ 를 눌러도 됩니다
- 설치된 시뮬레이터 이름 확인: `xcrun simctl list devices available`

#### 아이폰 실기기 (무료 Apple ID, Mac + Xcode)
단계별 상세 설명(명령어 위치, Xcode 화면 위치, 문제 해결): **[docs/IPHONE_INSTALL.md](docs/IPHONE_INSTALL.md)**
- 요약: Xcode에 Apple ID 로그인 → 아이폰 연결·신뢰·개발자 모드 → `open ios/Runner.xcworkspace` → TARGETS `Runner` → Signing & Capabilities에서 Personal Team → `flutter run --release` (또는 Xcode에서 Release로 ▶) → 아이폰 설정에서 개발자 신뢰
- 무료 계정 제한: 7일 뒤 다시 설치, 기기 3대·기기당 앱 3개, 서버 푸시 알림 불가. 다른 사람에게 배포(TestFlight)는 연 $99

## 4. 시연 흐름
1. 승무원 앱 설정(⚙️)에서 기체 번호(예: `HL8250`)·편명(예: `KE901`)·출발일 → **비행 시작** (담당 구역은 선택)
2. 승객 폰으로 `https://<웹 주소>/?tail=HL8250&seat=45A` QR 스캔 → 요청 전송
3. 승무원 앱에 즉시 알림 → 준비 시작/완료 → 승객 화면 상태가 바뀜
- 앱이 화면에 켜져 있는 동안 실시간으로 받습니다(화면 꺼짐 방지 기본 ON).

## 5. 이전 SwiftUI 앱 (`legacy/ios-swiftui/`)
Flutter 전환 전의 iOS 전용 승무원 앱입니다(외부 라이브러리 없이 REST·Realtime 직접 구현). `legacy/ios-swiftui/CabinCareCrew.xcodeproj`를 Xcode로 열어 실행할 수 있지만, v1.1.0 이후 기능은 들어 있지 않습니다.

## 보안 메모 (시연용 설정)
로그인 없이 누구나 요청을 조회·변경할 수 있습니다. 실제 서비스라면 승무원 로그인(Supabase Auth)을 붙이고 조회·수정 권한을 승무원에게만 줘야 합니다.
