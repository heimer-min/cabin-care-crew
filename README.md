# CABIN CARE Crew (Flutter)

기내 QR 서비스 요청 시스템의 **승무원 앱** — 갤럭시(Android)·아이폰(iOS) 공용 Flutter 버전

- 승객 웹·백엔드·기존 SwiftUI 버전: [`heimer-min/cabin-care`](https://github.com/heimer-min/cabin-care) (개발 명세서: `docs/SPEC.md`)
- 백엔드: 같은 Supabase 프로젝트 (`requests` 테이블, Realtime)

## 기능
| 기능 | 설명 |
|---|---|
| 요청 보드 | 담당 편명의 요청을 실시간 표시. 진행 중 / 접수됨 / 처리 중 / 완료 탭 |
| 요청 카드 | 좌석, 상태, 요청 항목·수량, 기내식 메뉴, 승객 메모, 경과 시간, 담당자 |
| 상태 변경 | 확인·처리 시작 → 완료 / 되돌리기 / 다시 열기 → 승객 화면에 즉시 반영 |
| 새 요청 알림 | 진동 + 알림 배너·소리 + 카드 금색 강조(NEW) |
| 지연 강조 | 10분 넘게 끝나지 않은 요청은 주황색 ⏰ |
| 연결 관리 | 🟢 실시간 / 🟡 연결 중 / 🔴 끊김, 끊기면 3초 후 자동 재연결 + 목록 재조회 |
| 설정 | 담당 편명, 승무원 이름, 알림음, 화면 꺼짐 방지 |

## 구조
```
lib/
├── main.dart                     앱 시작, 생명주기(복귀 시 재조회)
├── config.dart                   Supabase 주소·공개 키
├── theme.dart                    색상(남색·골드)·버튼 스타일
├── models/cabin_request.dart     요청 데이터, 상태(enum)
├── services/
│   ├── request_repository.dart   Supabase REST + Realtime
│   └── alerts.dart               알림·진동
├── state/request_store.dart      목록·연결·설정 상태 (ChangeNotifier)
├── screens/                      요청 보드, 설정
└── widgets/                      요청 카드, 연결 배지
tool/smoke_test.dart              서버 연결 점검 스크립트
```

## 실행
```bash
flutter pub get
```
```bash
flutter run
```
- 서버 점검: `dart run tool/smoke_test.dart` (테스트 요청을 넣고 지움)

### iPhone 시뮬레이터 (Mac)
Xcode 27+ 와 iOS 시뮬레이터가 필요합니다. `open -a Simulator` 후 `flutter run`.

### 갤럭시 실기기 (Mac 또는 Windows)
1. 폰: 설정 → 휴대전화 정보 → 소프트웨어 정보 → **빌드번호 7번 탭** → 개발자 옵션 → **USB 디버깅** 켜기
2. PC: Android Studio → SDK Manager → **Android SDK Command-line Tools** 설치 → `flutter doctor --android-licenses` 로 라이선스 동의
3. USB 연결 → 폰에서 디버깅 허용 → `flutter run`

### 아이폰 실기기
Mac + Xcode 필요. `ios/Runner.xcworkspace` 열기 → Signing & Capabilities 에서 개인 Apple ID 팀 선택 → 아이폰 연결 후 실행 (무료 계정은 7일마다 재설치)

## 시연 흐름
1. 승무원 앱 설정에서 편명(예: `DEMO`) 지정
2. 승객 폰으로 `https://<웹 주소>/?flight=DEMO&seat=24A` QR 스캔 → 요청 전송
3. 승무원 앱에 즉시 알림 → 처리 시작/완료 → 승객 화면 상태가 바뀜
