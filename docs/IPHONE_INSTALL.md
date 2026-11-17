# 아이폰 실기기에 승무원 앱 설치하기 (무료 Apple ID)

Mac, Xcode, 케이블만 있으면 승무원 앱을 내 아이폰에 직접 설치할 수 있습니다. 앱스토어나 TestFlight를 거치지 않고, Apple이 개발자에게 허용하는 "내 기기에 직접 설치" 방식을 쓰는 것이라 돈은 들지 않습니다. 대신 무료 Apple ID로 만든 서명은 7일만 유효해서, **설치한 앱은 7일이 지나면 열리지 않고** 다시 설치해야 합니다.

처음 한 번은 Xcode 로그인, 아이폰 신뢰, 개발자 모드, 서명 설정까지 해야 해서 단계가 많습니다. 두 번째부터는 6단계(설치)만 다시 하면 됩니다.

## 준비물
| 항목 | 내용 |
|---|---|
| Mac | Xcode 27 이상 설치됨 |
| 아이폰 | 잠금 해제 가능한 상태, 인터넷 연결 |
| 케이블 | 아이폰 ↔ Mac 데이터 전송이 되는 케이블 (충전 전용 케이블 X) |
| Apple ID | 아이폰에 쓰는 계정이든 다른 계정이든 상관없음 |

> 명령어는 모두 **터미널**에서, **프로젝트 폴더(`~/cabin-care-crew`)** 에서 실행합니다. 터미널을 열면 먼저 `cd ~/cabin-care-crew`.

---

## 1단계. 프로젝트 준비 (처음 한 번, 터미널)
```bash
cd ~/cabin-care-crew
```
```bash
flutter pub get
```
- `ios/` 폴더에 필요한 설정 파일이 만들어집니다. 이 프로젝트는 CocoaPods가 아니라 Swift Package Manager를 써서 `pod install`은 필요 없습니다.

## 2단계. Xcode에 Apple ID 로그인 (처음 한 번)
1. Xcode 실행 → 왼쪽 위 메뉴 **Xcode → Settings…** (단축키 `⌘ ,`)
2. 위쪽 탭 **Accounts** → 왼쪽 아래 **+** → **Apple Account** → Apple ID·비밀번호 로그인
3. 로그인되면 목록에 `(이름) (Personal Team)` 이 보입니다. 창 닫기

## 3단계. 아이폰 연결·신뢰 (처음 한 번)
1. 아이폰 **잠금 해제** → 케이블로 Mac에 연결
2. 아이폰에 **"이 컴퓨터를 신뢰하겠습니까?"** → **신뢰** → 아이폰 암호 입력
3. Mac에 "액세서리 연결을 허용하겠습니까?"가 뜨면 **허용**
4. 처음 연결하면 Xcode가 "Preparing iPhone for development…"(개발 준비)를 몇 분 동안 합니다. 끝날 때까지 기다립니다.

## 4단계. 아이폰 개발자 모드 켜기 (처음 한 번)
1. 아이폰 **설정 → 개인정보 보호 및 보안** → 맨 아래 **개발자 모드** → 켜기
   - 메뉴가 안 보이면: 3단계를 먼저 하고, 6단계에서 한 번 설치를 시도하면 나타납니다
2. **재시동** → 켜진 뒤 "개발자 모드를 켜시겠습니까?" → **켜기** → 암호 입력

## 5단계. 서명 설정 (처음 한 번, Xcode)
1. 터미널(프로젝트 폴더)에서 Xcode 프로젝트 열기
   ```bash
   open ios/Runner.xcworkspace
   ```
   (`Runner.xcodeproj`가 아니라 **`.xcworkspace`**)
2. 왼쪽 파일 목록 **맨 위의 파란 아이콘 `Runner`** 클릭 → 가운데에 설정 화면
3. 가운데 화면 왼쪽 목록의 **TARGETS → `Runner`** 선택 (안 보이면 가운데 화면 왼쪽 위 사이드바 버튼 □| 클릭)
4. 위쪽 탭 **Signing & Capabilities** → 그 아래 **All** 선택
5. **Automatically manage signing** 체크 → **Team**: `(이름) (Personal Team)`
6. 빨간 오류가 없으면 끝. 오류가 나면 아래 "문제 해결" 표

## 6단계. 설치 — 둘 중 하나

### 방법 A. Xcode에서 ▶ (화면으로 하기 편함)
1. Xcode 창 **맨 위 가운데** `Runner › iPhone 18 Pro` 에서 **`iPhone 18 Pro` 부분**을 클릭 → 목록의 **iOS Device** 아래 **내 아이폰 이름** 선택 (시뮬레이터 말고)
2. 메뉴 **Product → Scheme → Edit Scheme…**
   - 왼쪽 **Run** → 오른쪽 **Info** 탭 → **Build Configuration**: `Debug` → **`Release`** → **Close**
3. 왼쪽 위 **▶** (또는 `⌘ R`) → 첫 빌드는 몇 분 걸림
4. 아이폰에 앱이 설치되고 실행을 시도합니다 → 7단계로

### 방법 B. 터미널에서
1. 아이폰이 보이는지 확인
   ```bash
   flutter devices
   ```
   목록에 `내 이름의 iPhone (mobile) • 00008xxx-… • ios` 같은 줄이 있으면 OK. 안 보이면 아이폰 잠금 해제, 케이블·신뢰 확인
2. 설치 (기기를 물어보면 아이폰 번호 입력)
   ```bash
   flutter run --release
   ```
   - 특정 기기를 바로 지정: `flutter run --release -d <위 목록의 기기 ID>`
3. 설치·실행이 끝나면 터미널에서 `q` 로 연결을 끊어도 앱은 아이폰에 남습니다

> **꼭 Release로 설치**하세요. Debug로 설치한 Flutter 앱은 개발 중에 코드를 바로 바꿔 볼 수 있도록 Mac과 연결된 상태를 전제로 만들어집니다. 그래서 Xcode나 터미널과 연결돼 있을 때만 실행되고, 케이블을 뽑은 뒤 홈 화면에서 누르면 바로 꺼집니다. 시연이나 실제 사용에는 Release로 설치한 앱을 씁니다.

## 7단계. 개발자 신뢰 (처음 한 번, 아이폰)
처음 실행하면 **"신뢰하지 않는 개발자"** 창이 뜹니다.
1. 아이폰 **설정 → 일반 → VPN 및 기기 관리**
2. **개발자 앱** 아래 내 Apple ID 선택 → **"(Apple ID) 신뢰"** → **신뢰**
3. 홈 화면에서 **Cabin Crew** 앱 실행 → 알림 **허용**
4. ⚙️ 설정에서 기체 번호(예: `HL8250`), 편명(예: `KE901`), 출발일, 이름을 넣고 **비행 시작** → **완료**

## 7일 뒤 다시 설치
앱이 "더 이상 사용할 수 없음"으로 열리지 않으면 3단계(연결)만 하고 **6단계를 다시** 하면 됩니다. 설정·로그인은 그대로 남아 있습니다.

---

## 문제 해결
| 증상 / 오류 | 해결 |
|---|---|
| Team 목록이 비어 있음 | 2단계(Accounts 로그인) |
| `Failed to register bundle identifier` / `… is not available` | Signing & Capabilities의 **Bundle Identifier** 끝에 아무 글자 추가 (예: `com.cabincare.cabinCareCrew.min2026`) |
| `No devices` / `Communication with Apple failed` | 아이폰을 먼저 연결(3단계)한 뒤 다시 시도 — 무료 계정은 연결된 기기가 있어야 서명 가능 |
| `Developer Mode disabled` | 4단계 |
| `Device is busy (Preparing …)` | 개발 준비가 끝날 때까지 몇 분 기다림 |
| `flutter devices`에 아이폰이 없음 | 아이폰 잠금 해제, 신뢰 다시 확인, 다른 케이블·포트 |
| "신뢰하지 않는 개발자" | 7단계 (아이폰이 인터넷에 연결돼 있어야 함) |
| `maximum number of apps for free development profiles` | 무료 계정은 기기당 3개까지 → 예전에 설치한 개발용 앱 삭제 |
| 케이블을 뽑으니 앱이 바로 꺼짐 | Debug로 설치된 것 → 6단계를 Release로 다시 |
| 7일 뒤 앱이 안 열림 | 무료 계정 제한 → 6단계 다시 |

## 참고
- 5단계에서 팀을 고르면 `ios/Runner.xcodeproj/project.pbxproj` 에 `DEVELOPMENT_TEAM = …`(내 팀 ID)이 기록됩니다. 팀원마다 다른 값이라 **커밋하지 않는 것**을 권장합니다 (`git checkout ios/Runner.xcodeproj/project.pbxproj` 로 되돌릴 수 있지만, 되돌리면 다음 설치 때 팀을 다시 골라야 함).
- 다른 사람 아이폰에 배포하려면(TestFlight) Apple Developer Program(연 $99)이 필요합니다.
