# CABIN CARE 개발 명세서

> 기내 승객이 좌석의 QR 코드로 승무원에게 서비스를 요청하고, 승무원은 앱에서 실시간으로 확인·처리하는 시스템
> 문서 버전: v1.0 (2026-11-11) · 대상: 캡스톤 과제 시연용 프로토타입

---

## 1. 개요

| 항목 | 내용 |
|---|---|
| 목적 | 승무원 호출 버튼 대신 구체적인 요청(무엇을, 몇 개, 메모)을 미리 전달해 서비스 시간을 줄이고 정확도를 높임 |
| 사용자 | **승객** (갤럭시·아이폰 등 아무 휴대폰), **객실 승무원** (승무원용 기기) |
| 범위 | 요청 등록 → 실시간 전달 → 상태 처리(접수됨/준비 중/완료) → 승객 화면에 상태 반영 |
| 범위 밖 | 결제, 승무원 로그인/권한, 기내 로컬 서버(오프라인), 다국어 |

## 2. 시스템 구성

```
[승객 휴대폰]                    [Supabase]                       [승무원 기기]
 QR 스캔 → 웹(브라우저)  ──요청 등록──▶  PostgreSQL (requests)  ──실시간──▶  Flutter 앱 (갤럭시·아이폰)
                         ◀──상태 변경 실시간── Realtime(WebSocket) ◀──상태 변경──  / crew.html (웹 보드)
```

| 구성 요소 | 기술 | 위치 |
|---|---|---|
| 승객 웹 | HTML/CSS/JavaScript (빌드 도구 없음), supabase-js 2.118.0 | `passenger-web/index.html`, `passenger-web/app.js` |
| 승무원 웹 보드 (테스트·백업용) | HTML/JavaScript | `passenger-web/crew.html` |
| 데이터 계층 (웹 공통) | Supabase 연결 / 미설정 시 localStorage 시연 모드 | `passenger-web/api.js`, `passenger-web/config.js` |
| 승무원 앱 (현재) | Flutter 3.47 (Android·iOS), `supabase` Dart 패키지 | `lib/`, `android/`, `ios/` |
| 승무원 iOS 앱 (이전, 보관용) | SwiftUI, iOS 17+, 외부 라이브러리 없음 | `legacy/ios-swiftui/CabinCareCrew.xcodeproj` |
| 백엔드 | Supabase (PostgreSQL + PostgREST + Realtime), 서울 리전, 무료 플랜 | `supabase/schema.sql` |

## 3. 기능 명세

### 3.1 승객 웹

| ID | 기능 | 상세 |
|---|---|---|
| P-01 | QR 진입 | `?tail=HL8250&seat=45A` — QR에는 **기체 번호와 좌석만**(비행기에 한 번 붙이면 매일 그대로). 기체에서 운항 중인 운항편을 찾아 상단에 "✈ KE901 · 11월 12일 · 좌석 45A" 표시. 운항 중인 비행이 없으면 서비스 선택을 막고 `현재 운항 중인 항공편이 없습니다…` + [다시 확인], 승무원이 비행을 시작하면 자동으로 풀림. 휴대폰이 화면 꺼짐 등으로 실시간 이벤트를 놓쳐도 (재)연결·화면 복귀·네트워크 복구 때 다시 조회 |
| P-02 | 서비스 선택 | 5개 카테고리 (아래 3.3) |
| P-03 | 요청 작성 | 세부 항목 선택(필수), 수량 1~10(음료 및 다과·편의용품만, 나머지는 수량 없이 1로 저장), 좌석번호(형식 `24A`), 추가 메모(최대 300자) |
| P-04 | 기내식 메뉴 | 기내식 문의 선택 시 메뉴 사진 5종 중 선택(필수). 각 메뉴 `ⓘ 재료 보기` → 주요 재료·알레르기 유발 성분(시연용 예시) 시트, `이 메뉴로 문의하기`로 바로 선택 |
| P-11 | 좌석 QR 만들기 | `passenger-web/qr.html` (운영자용, 승객 화면에서 링크 안 함): 사이트 주소(자동)·**기체 번호**·좌석 범위(시연용 배치 전체 / 열 범위+문자 / 직접 입력) → A4 한 장 12장 인쇄. localhost 주소면 경고 |
| P-10 | 진행 표시 | 상단에 `서비스 선택 · 1 / 3 단계` + 금색 진행 막대 (누를 수 없는 형태) |
| P-05 | 내용 확인 | 편명·좌석·서비스·항목·메뉴·수량·메모 요약 후 전송 |
| P-06 | 전송 후 | 첫 화면으로 돌아가 `✓ 요청이 전달되었습니다` 안내(6초)와 내 요청 목록을 함께 표시. 방금 보낸 요청은 강조 |
| P-07 | 내 요청 목록 | 첫 화면(서비스 선택)에서만 표시. 가장 최근 1개만 보이고 `이전 요청 N개 더 보기`로 펼침(최대 20개). 상태·담당 승무원 실시간 표시. `완료된 요청 정리`로 완료된 것을 이 기기 목록에서 지움 (localStorage에 요청 id 보관) |
| P-08 | 긴급 안내 | 응급상황은 호출 버튼 사용 안내 문구 |
| P-09 | 요청 취소 | `접수됨`일 때만 승객이 취소(행 삭제). 그 사이 승무원이 확인했으면 취소하지 않고 안내 |

### 3.2 승무원 앱 (Flutter) / 승무원 웹 보드

| ID | 기능 | 상세 |
|---|---|---|
| C-01 | 요청 보드 | 연결된 운항편(편명+출발일)의 요청 목록. 탭: 접수됨(기본) / 준비 중 / 완료 (개수 표시) |
| C-02 | 정렬 | 접수됨·준비 중 탭: 오래 기다린 요청이 위 / 완료 탭: 최근 처리가 위 |
| C-03 | 요청 카드 | 좌석(크게), 상태 배지, 카테고리·항목·수량, 기내식 메뉴, 승객 메모, 요청 시각·경과 시간, 담당자 |
| C-04 | 지연 강조 | 접수 후 10분 이상 미완료 시 주황 테두리·⏰ |
| C-05 | 상태 변경 | 접수됨 → [확인·준비 시작] → 준비 중 → [완료] / [되돌리기], 완료 → 카드의 [⋯ 상세 보기]에서 [다시 열기] + 확인창 (완료 카드에는 큰 버튼 없음). 서버 상태가 그 사이 바뀌었으면(다른 승무원이 먼저 처리·승객 취소) 바꾸지 않고 최신 상태와 사유 안내. 완료 직후 5초간 [되돌리기] |
| C-06 | 새 요청 알림 | 진동 + 알림음 + 상단 배너 + 카드 금색 테두리·NEW (카드를 누르거나 상태를 바꿀 때까지 유지) |
| C-07 | 연결 상태 | 🟢 연결됨 / 🟡 연결 중 / 🔴 연결 끊김. 끊기면 3초 후 자동 재연결 + 목록 재조회 |
| C-08 | 설정 | 담당 편명, 승무원 이름(담당자 표시), 알림음, 화면 꺼짐 방지, 다시 연결 |
| C-09 | 새로고침 | 당겨서 새로고침, 앱 복귀 시 자동 재조회 (끊긴 동안 들어온 접수 요청은 NEW 표시) |
| C-10 | 대기 알림 | `접수됨` 상태로 5분·10분이 지나면 진동 + 알림 한 번씩 |
| C-11 | 담당 구역 | 설정에서 시작·끝 열 지정 시 그 범위 좌석의 요청만 목록·알림에 표시. 지금 접속한 다른 승무원 구역과 겹치면 빨간 경고 + 저장 막음 |
| C-16 | 운항편·비행 시작 | 설정의 `기체 번호`·`편명`·`출발일` → [비행 시작]: 서버에 운항편(`KE901-20261112`)을 만들고 그 기체에 연결(같은 운항편이 이미 시작돼 있으면 합류). 그 기체가 다른 운항편에 연결돼 있으면 확인창 후 그 비행을 종료하고 시작. [비행 종료]: 승객이 더 이상 요청 못 함, 목록은 남음. 요청 목록·실시간·배치 현황 모두 운항편 기준(날짜·시각 추정 없음). 헤더 `KE901 · 11/12` + 상태 알약 `HL8250 · 운항 중`/`비행 시작 전`/`비행 종료됨` |
| C-12 | 완료 목록 비우기 | 완료 탭의 요청을 이 기기에서만 숨김 (서버 데이터·승객 화면은 그대로) |
| C-15 | 배치 현황 | 설정 → `담당 구역 배치 현황 보기`. 같은 운항편에 앱을 켜 둔 승무원의 이름·담당 구역을 실시간 공유(Supabase Realtime Presence, DB 저장 없음). 좌석 배치도(시연용: 비즈니스 1–6열 2-2-2, 일반석 10–48열 3-4-3, 13열 없음)에 구역을 색으로 칠하고, 진행 중 요청 좌석에 점 표시. 구역별 완료·진행 건수 |
| C-17 | 승무원 웹 보드 | `crew.html?tail=HL8250`: 기체에서 운항 중인 운항편의 요청 표시(비행 시작·종료는 앱에서) |
| C-14 | 상세 보기 | 카드 오른쪽 위 `⋯` → 하단 시트에 서비스·항목·수량·메뉴·메모·요청/완료 시각·담당 표시 |
| C-13 | 승객 취소 표시 | 승객이 취소하면 카드가 사라지고 하단에 `24A 승객이 요청을 취소했습니다 (담요)` |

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
| `flight_uid` | text | null 가능, `flights.id` 참조 | 운항편. 승객이 `tail_no`로 요청하면 **서버 트리거가** 그 기체의 운항 중인 운항편을 넣음(없으면 `NO_ACTIVE_FLIGHT` 오류). v1.x 요청은 null |
| `tail_no` | text | null 가능 | 기체 번호 (QR 값) |

`flight`(편명)도 트리거가 운항편의 편명으로 채운다(예전 앱 호환).

### 4.1.1 `public.aircraft` · `public.flights` 테이블 (v2.0)
| 테이블 | 컬럼 | 설명 |
|---|---|---|
| `aircraft` | `tail_no`(PK, `^[A-Z0-9-]{2,10}$`), `model`, `created_at` | 실제 비행기. 비행 시작 때 없으면 자동 추가 |
| `flights` | `id`(PK, `편명-YYYYMMDD`), `flight_no`, `flight_date`, `tail_no`(FK), `status`(active/closed), `started_at`, `ended_at` | 운항편. **기체 하나에 active는 하나만**(부분 유니크 인덱스) |

- 편명(KE901)은 매일 같은 번호로 운항하는 노선, 기체 번호(HL8250)는 실제 비행기, 운항편 = 편명 + 출발일
- 함수: `start_flight(p_flight_no, p_flight_date, p_tail_no, p_replace)` / `end_flight(p_id)` (security definer — 승무원 앱이 호출. 그 기체가 다른 운항편에 연결돼 있으면 `TAIL_BUSY:<id>`, `p_replace = true`면 그 비행을 종료하고 시작)

### 4.2 상태 전이

```
pending(접수됨) ──확인·준비 시작──▶ in_progress(준비 중) ──완료──▶ done(완료)
        ▲                                   │                         │
        └────────────── 되돌리기 ───────────┘◀────── 다시 열기 ────────┘
```
- `pending`으로 되돌리면 `handled_by`는 비움
- 상태 변경은 `status = 이전 상태` 조건을 붙여서 보낸다 (두 승무원이 동시에 눌러도 먼저 누른 쪽만 반영)
- 승객 취소는 `pending`일 때만 행을 삭제한다

### 4.3 접근 권한 (RLS) — ⚠️ 시연용

| 동작 | 대상 | 조건 |
|---|---|---|
| INSERT | anon | `status = 'pending'` 이고 `handled_by` 없음 |
| SELECT | anon | 전체 |
| UPDATE | anon | `status`, `handled_by` 컬럼만 (컬럼 단위 GRANT) |
| DELETE | anon | 전체 (시연 데이터 정리용) |
| `aircraft`·`flights` SELECT | anon | 전체 |
| `aircraft`·`flights` 변경 | anon | 직접 불가, `start_flight`·`end_flight` 함수로만 |

실서비스 전환 시: 승무원 로그인(Supabase Auth) 후에만 SELECT/UPDATE/DELETE 허용, 승객은 본인 요청 id로만 조회.

## 5. 인터페이스 명세

### 5.1 REST (PostgREST)
기본 주소 `https://<project>.supabase.co/rest/v1`, 헤더 `apikey: <publishable key>`

| 용도 | 메서드 · 경로 |
|---|---|
| 운항편 요청 목록 | `GET /requests?select=*&flight_uid=eq.KE901-20261112&order=created_at.desc&limit=200` |
| 기체의 운항 중인 운항편 | `GET /flights?select=*&tail_no=eq.HL8250&status=eq.active` |
| 비행 시작 / 종료 | `POST /rpc/start_flight` `{p_flight_no, p_flight_date, p_tail_no, p_replace}` / `POST /rpc/end_flight` `{p_id}` |
| 요청 등록 | `POST /requests` (본문: `tail_no`, `seat`, `category`…, `Prefer: return=representation`. `flight_uid`·`flight`는 서버가 채움) |
| 상태 변경 | `PATCH /requests?id=eq.<id>&status=eq.<이전 상태>` (본문: `{"status": "...", "handled_by": "..."}`, 바뀐 행이 없으면 충돌) |
| 승객 취소 | `DELETE /requests?id=eq.<id>&status=eq.pending` (`Prefer: return=representation`, 지워진 행이 없으면 취소 불가) |
| 운항편 데이터 삭제 | `DELETE /requests?flight_uid=eq.<운항편>` |

### 5.2 Realtime (WebSocket, Phoenix 프로토콜)
- 접속: `wss://<project>.supabase.co/realtime/v1/websocket?apikey=<key>&vsn=1.0.0`
- 구독: `phx_join` + `postgres_changes: [{event:"*", schema:"public", table:"requests", filter:"flight_uid=eq.<운항편>"}]`, 운항편 시작·종료는 `table:"flights"` (승객 웹 `tail_no=eq.<기체>`, 앱 `id=eq.<운항편>`)
- 수신: `event: "postgres_changes"` → `payload.data.type` (INSERT/UPDATE/DELETE), `payload.data.record`
- 25초마다 `heartbeat` 전송
- 승무원 배치: 채널 `crew-presence-<운항편 id>`, presence key = 기기 id, payload `{name, from, to}` (구역 열 번호, 없으면 null)
- 참고: 필터가 걸린 구독에는 DELETE 이벤트가 오지 않는다. 앱은 DELETE 만 필터 없이 따로 구독하고(이벤트에는 `id` 만 옴) 목록에 있는 id 면 지운다. 재연결·복귀 시에도 목록을 다시 조회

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
| Flutter | 3.47.9, Android SDK 37 / NDK 28.2, 실기기 갤럭시 S24 FE (Android 17) |
| 백엔드 | Supabase 무료 플랜 (7일 미사용 시 일시 정지 → 대시보드에서 Restore) |
| 웹 호스팅 | Netlify (정적 배포) |

실행 방법은 루트 [README.md](../README.md) 참고.

## 8. 향후 계획
- 웹 Netlify 재배포, 좌석별 QR 코드 생성기
- (선택) 승무원 로그인, 다국어, 웹 푸시
- 앱이 꺼져 있거나 백그라운드일 때도 받는 푸시 알림(FCM·APNs)
