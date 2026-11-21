# 토끼 승무원 캐릭터 — 자세별 그림 만들기

AI 기내 도우미의 얼굴로 쓰는 토끼 승무원 캐릭터를 여러 자세로 늘리기 위한 안내다. 같은 캐릭터로 보이려면 **처음 그림(손을 귀에 댄 자세)을 참고 이미지로 함께 넣고**, 아래 '공통 설명'을 매번 앞에 붙인다.

## 만드는 순서
1. 이미지 생성 AI에 **처음 그림을 참고 이미지로 올리고**, `공통 설명 + 자세 문장`을 넣는다
2. 바탕은 **단색(연한 크림 또는 흰색)**으로 — 배경을 깔끔하게 지우기 쉽다. 세로 3:4 권장
3. 마음에 드는 그림을 `docs/design/character/원본/`에 저장
4. 배경 지우기(프로젝트 폴더에서, 인터넷·설치 필요 없음):
   ```
   swift tool/cutout.swift 원본.png 결과.png
   ```
5. 같은 캐릭터인지 확인: 귀 모양(왼쪽 귀 안쪽이 분홍), 하늘색 리본, 하늘색 재킷·스카프, 흰 치마, 남색 구두, 볼 터치

## 공통 설명 (매번 앞에 붙임)
```
Same character as the reference image: a cute anthropomorphic white bunny flight attendant,
long upright ears (inner ear soft pink), a light sky-blue ribbon bow on one ear, big brown eyes,
rosy cheeks, small pink nose, gentle smile. Uniform: light sky-blue (#99CCFF tone) tailored jacket
with gold buttons and a small gold wing pin, sky-blue neck scarf tied at the side, white pencil skirt,
navy low heels, white fluffy tail. Soft storybook illustration, warm cream lighting,
full body, plain solid cream background, no text, no logos, centered, 3:4.
```
(이름표 글자는 AI가 엉뚱하게 쓰는 일이 많아 `no text`로 빼고, 필요하면 앱에서 얹는다)

## 자세 목록 — 앱에서 쓸 곳
| # | 자세 | 넣을 문장 | 쓸 곳 |
|---|---|---|---|
| 1 | 공손한 배꼽 인사 | `bowing politely with both hands folded in front at the waist, eyes gently closed` | AI 첫 인사, 요청 완료 |
| 2 | 손바닥으로 안내 | `standing and gesturing to the side with an open palm, welcoming smile` | 화면 안내, 빈 화면 |
| 3 | 음료 트레이 | `holding a small silver tray with a cup of coffee and a glass of juice, smiling` | 음료 요청, 접수됨 |
| 4 | 기내 카트 | `pushing a small airline service cart, looking at the viewer cheerfully` | 준비 중 |
| 5 | 담요 건네기 | `holding out a neatly folded light-blue blanket with both hands` | 편의용품 요청 |
| 6 | 메모하기 | `holding a small notepad and pen, writing down an order attentively` | AI가 답을 만드는 중(기다림) |
| 7 | 귀 기울이기 | `one hand cupped behind an ear, listening carefully, curious expression` | 음성·질문 받는 중 |
| 8 | 생각하는 중 | `finger on chin, looking up thoughtfully, small question mark feeling` | 잘 모르는 질문, 다시 물어보기 |
| 9 | 미안해요 | `apologetic small bow, hands together, slightly worried eyebrows` | 오류, 품절, 이용 불가 |
| 10 | 엄지 척 / OK | `giving a cheerful thumbs-up with a wink` | 요청 보냄 성공 |
| 11 | 안전 시연 | `demonstrating a seatbelt buckle like a safety demonstration` | 안전 안내 |
| 12 | 손 흔들며 작별 | `waving goodbye with one hand, warm smile` | 비행 종료, 착륙 인사 |
| 13 | 창밖 가리키기 | `pointing toward an airplane window with clouds outside, excited` | 도착 정보·현지 시각 |
| 14 | 비행기 모형 | `holding a small toy airplane model up proudly` | 항공편 정보 |

## 크기 기준 (앱에 넣을 때)
- 원본은 전신, 앱에는 잘라서: **상반신(귀~가슴)** = 상단 배너 프로필, **얼굴** = 말풍선 옆 작은 동그라미
- 투명 PNG, 긴 변 800px 정도(웹 용량을 위해 WebP로 바꿔 넣을 수 있음)
