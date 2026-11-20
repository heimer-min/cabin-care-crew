# CabinEmoji.ttf

웹 빌드에서 이모지가 흑백 기호 글꼴로 그려지는 문제(UI_SPEC 7.5)를 막으려고 넣은 **Noto Color Emoji의 부분 글꼴**입니다.
앱이 쓰는 이모지 11개(☕ ⚠ ✨ 🌐 🍽 💬 📋 🛍 🛎 🛏 🪟)만 담았습니다(COLRv1, 약 14KB).

- 원본: Noto Color Emoji (Google Fonts), SIL Open Font License 1.1 — https://openfontlicense.org
- 만든 방법: Google Fonts에서 위 글자만 담은 글꼴을 받아 `pyftsubset`으로 SVG 표를 빼고 같은 글자만 남김
- 새 이모지를 화면에 넣으면 이 글꼴에도 더해야 웹에서 컬러로 보입니다
