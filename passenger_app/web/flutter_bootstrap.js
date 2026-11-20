{{flutter_js}}
{{flutter_build_config}}

// (시연 브랜치) 웹 빌드는 기본이 흑백 이모지 글꼴 → 앱과 같은 컬러 이모지(🛎 ☕ 🛏 …)로 (UI_SPEC 7.5)
_flutter.loader.load({
  config: { useColorEmoji: true },
});
