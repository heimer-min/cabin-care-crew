# CabinEmoji.ttf

웹 빌드에서 이모지가 흑백 기호 글꼴로 그려지는 문제(UI_SPEC 7.5)를 막으려고 넣은 **Noto Color Emoji의 부분 글꼴**입니다.
앱이 쓰는 이모지 16개(☕ ⚠ ✨ 🌐 🍽 💬 📋 🛍 🛎 🛏 🪟 + AI 기다림 문구 🌤 📰 📘 🔎 📍)만 담았습니다(COLRv1, 약 24KB, 띄어쓰기 글자는 넣지 않음 — 넣으면 띄어쓰기가 넓어짐).

- 원본: Noto Color Emoji (Google Fonts), SIL Open Font License 1.1 — https://openfontlicense.org
- 만든 방법: Google Fonts에서 위 글자만 담은 글꼴을 받아 `pyftsubset`으로 SVG 표를 빼고 같은 글자만 남김
- 새 이모지를 화면에 넣으면 이 글꼴에도 더해야 웹에서 컬러로 보입니다

# CabinKR-Regular.ttf · CabinKR-Bold.ttf

웹 빌드에서 한글을 입력할 때 조합 중인 글자가 잠깐 □×로 보이고 버벅이던 문제(UI_SPEC 7.5)를 막으려고 넣은 **Noto Sans KR의 부분 글꼴**입니다.
Flutter 웹은 앱에 없는 글자를 만나면 그때그때 Google 글꼴 서버에서 조각을 받아 오는데, 받는 동안 빈 글자(□×)로 그려졌습니다.

- 원본: Noto Sans KR 가변 글꼴 (github.com/google/fonts `ofl/notosanskr`), SIL Open Font License 1.1
- 만든 방법: `fontTools.varLib.instancer`로 굵기 400·800 고정본을 만든 뒤 `pyftsubset`으로 영문·라틴 확장(프랑스어·독일어·스페인어)·문장부호·한글 음절 11,172자·자모만 남김 (각 약 2.9MB)
- 굵기 2개만 넣음: 400~500은 보통, 600~900은 굵게(800)로 그려짐 (용량 때문에)
- 테마의 `fontFamilyFallback`에 들어가 한글 글자에만 쓰이고 영문은 기본 글꼴 그대로 (`lib/main.dart` `_webTheme`)
- 일본어·중국어 한자는 넣지 않아 그 언어는 예전처럼 그때그때 받아 옴
