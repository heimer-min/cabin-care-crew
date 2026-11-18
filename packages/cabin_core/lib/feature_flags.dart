/// 기능 스위치 — 시연 타입(A·B·C·D)마다 켤 기능을 고른다.
///
/// 값은 빌드할 때 `config/types/<타입>.json`에서 정해진다.
///   flutter run --dart-define-from-file=config/types/typeC.json
/// 파일 없이 실행하면 모든 스위치가 꺼진 "기본" 구성이다.
///
/// 규칙
/// - 스위치는 화면의 "입구"(탭, 버튼, 설정 한 줄, 화면 교체 지점)에서만 확인한다.
///   기능 폴더(`lib/features/<기능>/`) 안쪽 코드는 스위치를 몰라야 한다.
/// - 값이 `const`라서, 꺼진 기능의 코드는 릴리스 빌드에서 빠진다(앱 용량에 영향 없음).
/// - 이 파일은 Flutter를 import하지 않는다 → `tool/use_type.dart`가 같은 목록으로 검사한다.
library;

/// 기능 하나의 정보 (이름표, 다른 기능 의존)
class FeatureSpec {
  const FeatureSpec(this.key, this.label, {this.requires = const []});

  /// 설정 파일 키 (예: FEATURE_AI_CHAT)
  final String key;

  /// 화면·안내에 쓰는 이름
  final String label;

  /// 이 기능이 켜지려면 같이 켜져 있어야 하는 기능의 키
  final List<String> requires;
}

class Flags {
  Flags._();

  /// 시연 타입 이름 (A·B·C·D, 파일 없이 실행하면 '기본')
  static const buildType = String.fromEnvironment('BUILD_TYPE', defaultValue: '기본');

  /// 1. 로컬 AI(젯슨) 챗봇·자연어 요청
  static const aiChat = bool.fromEnvironment('FEATURE_AI_CHAT');

  /// 3. 기울이면 빛이 반사되는 홀로그램 티켓 카드 (고객 앱)
  static const holoTicket = bool.fromEnvironment('FEATURE_HOLO_TICKET');

  /// 4. 승무원 개인 로그인 (끄면 지금처럼 이름을 직접 입력)
  static const crewLogin = bool.fromEnvironment('FEATURE_CREW_LOGIN');

  /// 5. 승무원 앱에서 편명·기체·출발일·구역 직접 입력 (v4 2단계). 로그인 구성은 꺼 두면 운영 페이지 배치대로 자동 연결.
  ///    로그인을 안 쓰는 구성은 누가 쓰는지 몰라 배치를 받을 수 없으므로 이 스위치와 관계없이 직접 입력
  static const manualFlight = bool.fromEnvironment('FEATURE_MANUAL_FLIGHT');

  /// 모든 기능 목록 — 새 기능을 만들면 여기와 위 상수, config/types/*.json에 함께 추가한다
  static const specs = [
    FeatureSpec('FEATURE_AI_CHAT', 'AI 챗봇'),
    FeatureSpec('FEATURE_HOLO_TICKET', '홀로 티켓'),
    FeatureSpec('FEATURE_CREW_LOGIN', '승무원 로그인'),
    FeatureSpec('FEATURE_MANUAL_FLIGHT', '운항편 직접 입력', requires: ['FEATURE_CREW_LOGIN']),
  ];

  static const _values = {
    'FEATURE_AI_CHAT': aiChat,
    'FEATURE_HOLO_TICKET': holoTicket,
    'FEATURE_CREW_LOGIN': crewLogin,
    'FEATURE_MANUAL_FLIGHT': manualFlight,
  };

  static bool isOn(String key) => _values[key] ?? false;

  /// 설정 화면에 보여 줄 한 줄 (예: "타입 C · 승무원 로그인 켜짐 · AI 챗봇 꺼짐 · …")
  static String summary() => [
        buildType == '기본' ? '기본 구성' : '타입 $buildType',
        for (final s in specs) '${s.label} ${isOn(s.key) ? '켜짐' : '꺼짐'}',
      ].join(' · ');

  /// 잘못된 조합(필요한 기능이 꺼져 있음)을 찾아 문장으로 돌려준다. 문제가 없으면 빈 목록
  static List<String> problems([Map<String, bool>? values]) {
    final v = values ?? _values;
    final label = {for (final s in specs) s.key: s.label};
    return [
      for (final s in specs)
        if (v[s.key] == true)
          for (final need in s.requires)
            if (v[need] != true) '${s.label}을(를) 켜려면 ${label[need] ?? need}도 켜야 합니다',
    ];
  }
}
