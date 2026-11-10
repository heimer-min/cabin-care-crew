> 📌 이 파일은 [`heimer-min/cabin-care`](https://github.com/heimer-min/cabin-care) 저장소 `docs/SPEC.md` 의 사본입니다. 문서 안의 상대 경로 링크(web/, web-original/, ios/)는 그 저장소 기준입니다. 수정은 원본에서 먼저 하고 복사하세요.

# CABIN CARE 개발 명세서

> 기내 승객이 좌석의 QR 코드로 승무원에게 서비스를 요청하고, 승무원은 앱에서 실시간으로 확인·처리하는 시스템
> 문서 버전: v1.0 (2026-11-11) · 대상: 캡스톤 과제 시연용 프로토타입

---

## 1. 개요

| 항목 | 내용 |
|---|---|
| 목적 | 승무원 호출 버튼 대신 구체적인 요청(무엇을, 몇 개, 메모)을 미리 전달해 서비스 시간을 줄이고 정확도를 높임 |
| 사용자 | **승객** (갤럭시·아이폰 등 아무 휴대폰), **객실 승무원** (승무원용 기기) |
| 범위 | 요청 등록 → 실시간 전달 → 상태 처리(접수됨/처리 중/완료) → 승객 화면에 상태 반영 |
| 범위 밖 | 결제, 승무원 로그인/권한, 기내 로컬 서버(오프라인), 다국어 |

## 2. 시스템 구성

```
[승객 휴대폰]                    [Supabase]                       [승무원 기기]
 QR 스캔 → 웹(브라우저)  ──요청 등록──▶  PostgreSQL (requests)  ──실시간──▶  iOS 앱 (SwiftUI)
                         ◀──상태 변경 실시간── Realtime(WebSocket) ◀──상태 변경──  / crew.html (웹 보드)
```

| 구성 요소 | 기술 | 위치 |
|---|---|---|
| 승객 웹 | HTML/CSS/JavaScript (빌드 도구 없음), supabase-js 2.118.0 | `web/index.html`, `web/app.js` |
| 승무원 웹 보드 (테스트·백업용) | HTML/JavaScript | `web/crew.html` |
| 데이터 계층 (웹 공통) | Supabase 연결 / 미설정 시 localStorage 시연 모드 | `web/api.js`, `web/config.js` |
| 승무원 iOS 앱 | SwiftUI, iOS 17+, 외부 라이브러리 없음 | `ios/CabinCareCrew.xcodeproj` |
| 백엔드 | Supabase (PostgreSQL + PostgREST + Realtime), 서울 리전, 무료 플랜 | `supabase/schema.sql` |

## 3. 기능 명세

### 3.1 승객 웹

| ID | 기능 | 상세 |
|---|---|---|
| P-01 | QR 진입 | `?flight=KE123&seat=24A` 파라미터로 편명·좌석 자동 입력. 상단에 "✈ KE123 · 좌석 24A" 표시 |
| P-02 | 서비스 선택 | 5개 카테고리 (아래 3.3) |
| P-03 | 요청 작성 | 세부 항목 선택(필수), 수량 1~10, 좌석번호(형식 `24A`), 추가 메모(최대 300자) |
| P-04 | 기내식 메뉴 | 기내식 문의 선택 시 메뉴 사진 5종 중 선택(필수) |
| P-05 | 내용 확인 | 편명·좌석·서비스·항목·메뉴·수량·메모 요약 후 전송 |
| P-06 | 진행 상태 | 전송 후 접수됨 → 처리 중 → 완료 진행 막대, 담당 승무원 이름 실시간 표시 |
| P-07 | 내 요청 목록 | 첫 화면에 이 기기에서 보낸 최근 요청 5개와 상태 표시 (localStorage에 요청 id 보관) |
| P-08 | 긴급 안내 | 응급상황은 호출 버튼 사용 안내 문구 |

### 3.2 승무원 앱 (iOS) / 승무원 웹 보드

| ID | 기능 | 상세 |
|---|---|---|
| C-01 | 요청 보드 | 담당 편명의 요청 목록. 탭: 진행 중 / 접수됨 / 처리 중 / 완료 (개수 표시) |
| C-02 | 정렬 | 진행 중 탭: 오래 기다린 요청이 위 / 완료 탭: 최근 처리가 위 |
| C-03 | 요청 카드 | 좌석(크게), 상태 배지, 카테고리·항목·수량, 기내식 메뉴, 승객 메모, 요청 시각·경과 시간, 담당자 |
| C-04 | 지연 강조 | 접수 후 10분 이상 미완료 시 주황 테두리·⏰ |
| C-05 | 상태 변경 | 접수됨 → [확인·처리 시작] → 처리 중 → [완료] / [되돌리기], 완료 → [다시 열기] |
| C-06 | 새 요청 알림 | 진동 + 알림음 + 상단 배너 + 카드 금색 테두리·NEW (8초) |
| C-07 | 연결 상태 | 🟢 실시간 / 🟡 연결 중 / 🔴 끊김. 끊기면 3초 후 자동 재연결 + 목록 재조회 |
| C-08 | 설정 | 담당 편명, 승무원 이름(담당자 표시), 알림음, 화면 꺼짐 방지, 다시 연결 |
| C-09 | 새로고침 | 당겨서 새로고침, 앱 복귀 시 자동 재조회 |

### 3.3 서비스 카테고리

| category | 표시명 | 세부 항목 |
|---|---|---|
| `drink` | ☕ 음료 및 다과 | 생수, 탄산음료, 주스, 커피, 차, 기타 음료 |
| `comfort` | 🛏️ 편의용품 | 담요, 베개, 안대, 귀마개, 기타 용품 |
| `meal` | 🍽️ 기내식 문의 | 제공 메뉴 문의, 식사 시점 문의, 메뉴 변경 가능 여부, 알레르기 문의, 기타 식사 문의 |
| `duty` | 🛍️ 면세품 문의 | 상품 정보, 재고 여부, 가격 문의, 구매 절차, 기타 문의 |
| `other` | 💬 기타 요청 | 좌석·시설 문의, 기내 환경 문의, 서비스 문의, 기타 |

기내식 메뉴(시연용): 첫 번째 식사 — 비빔밥(한식), 소고기 스튜(굴라시)와 으깬 감자(양식), 두부커리와 쌀밥(아시아식) / 두 번째 식사 — 잡채밥(한식), 블랙빈소스의 소고기 요리와 달걀 볶음밥(중식)

## 4. 데이터 명세

### 4.1 `public.requests` 테이블

| 컬럼 | 타입 | 제약 | 설명 |
|---|---|---|---|
| `id` | uuid | PK, 기본값 `gen_random_uuid()` | 요청 ID |
| `created_at` | timestamptz | 기본값 `now()` | 요청 시각 |
| `updated_at` | timestamptz | 트리거로 자동 갱신 | 마지막 변경 시각 |
| `flight` | text | 1~10자, 기본 `DEMO` | 편명 (QR `flight`) |
| `seat` | text | `^[1-9][0-9]{0,2}[A-Z]$` | 좌석 (예: 24A) |
| `category` | text | drink/comfort/meal/duty/other | 카테고리 코드 |
| `category_label` | text | ≤30자 | 카테고리 표시명 |
| `item` | text | ≤40자 | 세부 항목 |
| `meal` | text | null 가능, ≤60자 | 선택한 기내식 |
| `quantity` | int | 1~10 | 수량 |
| `note` | text | null 가능, ≤300자 | 승객 메모 |
| `status` | text | pending/in_progress/done | 상태 |
| `handled_by` | text | null 가능, ≤30자 | 담당 승무원 |

### 4.2 상태 전이

```
pending(접수됨) ──확인·처리 시작──▶ in_progress(처리 중) ──완료──▶ done(완료)
        ▲                                   │                         │
        └────────────── 되돌리기 ───────────┘◀────── 다시 열기 ────────┘
```
- `pending`으로 되돌리면 `handled_by`는 비움

### 4.3 접근 권한 (RLS) — ⚠️ 시연용

| 동작 | 대상 | 조건 |
|---|---|---|
| INSERT | anon | `status = 'pending'` 이고 `handled_by` 없음 |
| SELECT | anon | 전체 |
| UPDATE | anon | `status`, `handled_by` 컬럼만 (컬럼 단위 GRANT) |
| DELETE | anon | 전체 (시연 데이터 정리용) |

실서비스 전환 시: 승무원 로그인(Supabase Auth) 후에만 SELECT/UPDATE/DELETE 허용, 승객은 본인 요청 id로만 조회.

## 5. 인터페이스 명세

### 5.1 REST (PostgREST)
기본 주소 `https://<project>.supabase.co/rest/v1`, 헤더 `apikey: <publishable key>`

| 용도 | 메서드 · 경로 |
|---|---|
| 편명별 목록 | `GET /requests?select=*&flight=eq.KE123&order=created_at.desc&limit=200` |
| 요청 등록 | `POST /requests` (본문: 4.1 컬럼, `Prefer: return=representation`) |
| 상태 변경 | `PATCH /requests?id=eq.<id>` (본문: `{"status": "...", "handled_by": "..."}`) |
| 편명 데이터 삭제 | `DELETE /requests?flight=eq.<flight>` |

### 5.2 Realtime (WebSocket, Phoenix 프로토콜)
- 접속: `wss://<project>.supabase.co/realtime/v1/websocket?apikey=<key>&vsn=1.0.0`
- 구독: `phx_join` + `postgres_changes: [{event:"*", schema:"public", table:"requests", filter:"flight=eq.<편명>"}]`
- 수신: `event: "postgres_changes"` → `payload.data.type` (INSERT/UPDATE/DELETE), `payload.data.record`
- 25초마다 `heartbeat` 전송
- 참고: 필터가 걸린 구독에는 DELETE 이벤트가 오지 않으므로, 앱은 재연결·복귀 시 목록을 다시 조회

## 6. 비기능 요구사항

| 항목 | 기준 |
|---|---|
| 실시간성 | 승객 전송 → 승무원 화면 표시 약 1초 (실측) |
| 지원 환경 | 승객: 최신 모바일 브라우저 (iOS Safari, Android Chrome) / 승무원 앱: iOS 17 이상 |
| 화면 | 모바일 우선, 최대 폭 480px (웹) |
| 보안 | 공개 키(publishable)만 클라이언트에 포함, secret 키 사용 금지. 출력 시 HTML 이스케이프 |
| 장애 대응 | 실시간 끊김 시 자동 재연결, 전송 실패 시 재시도·호출 버튼 안내 |

## 7. 개발·실행 환경

| 항목 | 버전 |
|---|---|
| macOS | 27.2.1 (MacBook Air M2, 8GB) |
| Xcode | 27.2 (iOS 27.2 SDK / 시뮬레이터) |
| 백엔드 | Supabase 무료 플랜 (7일 미사용 시 일시 정지 → 대시보드에서 Restore) |
| 웹 호스팅 | Netlify (정적 배포) |

실행 방법은 루트 [README.md](../README.md) 참고.

## 8. 향후 계획
- 승무원 앱을 **Flutter**로 전환해 갤럭시·아이폰 모두 지원 (별도 저장소 `cabin-care-crew`)
- 웹 Netlify 재배포, 좌석별 QR 코드 생성기
- (선택) 승무원 로그인, 구역(갤리)별 필터, 다국어, 웹 푸시
