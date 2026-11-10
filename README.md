# CABIN CARE Crew (Flutter)

기내 QR 서비스 요청 시스템의 **승무원 앱** — 갤럭시(Android)·아이폰(iOS) 공용 Flutter 버전

- 승객 웹·백엔드·기존 SwiftUI 버전: [`heimer-min/cabin-care`](https://github.com/heimer-min/cabin-care) (개발 명세서: `docs/SPEC.md`)
- 백엔드: 같은 Supabase 프로젝트 (`requests` 테이블, Realtime)
- 현재 버전: **v1.1.0** — 변경 이력 [CHANGELOG.md](CHANGELOG.md), 개발 과정·문제 해결 [docs/DEVELOPMENT_LOG.md](docs/DEVELOPMENT_LOG.md)

## 기능
| 기능 | 설명 |
|---|---|
| 요청 보드 | 담당 편명·운항일의 요청을 실시간 표시. 접수됨 / 준비 중 / 완료 탭 |
| 요청 카드 | 좌석, 상태, 요청 항목·수량, 기내식 메뉴, 승객 메모, 경과 시간, 담당자, `⋯` 상세 보기 |
| 상태 변경 | 확인·준비 시작 → 완료(5초간 되돌리기) / 되돌리기, 완료는 상세 보기에서 확인 후 다시 열기. 동시에 누르면 먼저 누른 쪽만 반영 |
| 새 요청 알림 | 진동 + 알림 배너·소리 + 카드 금색 강조(NEW, 확인할 때까지) |
| 대기 알림 | 접수된 채 5분·10분이 지나면 다시 알림 |
| 지연 강조 | 10분 넘게 끝나지 않은 요청은 주황색 ⏰ |
| 승객 취소 | 승객이 취소하면 카드가 사라지고 안내 |
| 담당 구역 | 시작·끝 열 범위의 요청만 표시. 다른 승무원 구역과 겹치면 경고 |
| 담당 구역 배치 현황 | 좌석 배치도에 승무원별 구역 색, 구역별 완료·진행 건수 |
| 운항일 | 같은 편명은 매일 운항하므로 날짜로 구분 |
| 연결 관리 | 🟢 연결됨 / 🟡 연결 중 / 🔴 연결 끊김, 끊기면 3초 후 자동 재연결 + 목록 재조회 |
| 설정 | 담당 편명, 운항일, 승무원 이름, 담당 구역, 알림음, 화면 꺼짐 방지, 완료 목록 비우기 |

## 구조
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
tool/smoke_test.dart              서버 연결 점검 스크립트
tool/make_icons.py                앱·알림 아이콘 생성 (python3 tool/make_icons.py, Pillow 필요)
```

## 실행
```bash
flutter pub get
```
```bash
flutter run
```
- 서버 점검: `dart run tool/smoke_test.dart` (테스트 요청을 넣고 지움)
- 갤럭시에서 `flutter run` 설치가 실패하면(삼성 보안 폴더 등 추가 사용자): `flutter build apk --debug` → `adb install -r --user 0 build/app/outputs/flutter-apk/app-debug.apk`

### iPhone 시뮬레이터 (Mac)
Xcode 27+ 와 iOS 시뮬레이터가 필요합니다. `open -a Simulator` 후 `flutter run`.

### 갤럭시 실기기 (Mac 또는 Windows)
1. 폰: 설정 → 휴대전화 정보 → 소프트웨어 정보 → **빌드번호 7번 탭** → 개발자 옵션 → **USB 디버깅** 켜기
2. PC: Android Studio → SDK Manager → **Android SDK Command-line Tools** 설치 → `flutter doctor --android-licenses` 로 라이선스 동의
3. USB 연결 → 폰에서 디버깅 허용 → `flutter run`

### 아이폰 실기기
Mac + Xcode 필요. `ios/Runner.xcworkspace` 열기 → Signing & Capabilities 에서 개인 Apple ID 팀 선택 → 아이폰 연결 후 실행 (무료 계정은 7일마다 재설치)

## 시연 흐름
1. 승무원 앱 설정에서 편명(예: `DEMO`)·운항일·담당 구역 지정
2. 승객 폰으로 `https://<웹 주소>/?flight=DEMO&seat=24A` QR 스캔 → 요청 전송
3. 승무원 앱에 즉시 알림 → 준비 시작/완료 → 승객 화면 상태가 바뀜
