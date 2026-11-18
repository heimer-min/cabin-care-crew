/// 시연 노선의 공항 (DB `airports` 표와 같은 코드, 운영 페이지는 tool/export_shared.dart로 받아 씀). [한국어 도시, 영어 도시]
const airports = <String, (String, String)>{
  'ICN': ('인천', 'Incheon'),
  'GMP': ('김포', 'Gimpo'),
  'CJU': ('제주', 'Jeju'),
  'NRT': ('도쿄/나리타', 'Tokyo Narita'),
  'KIX': ('오사카/간사이', 'Osaka Kansai'),
};

const _airportCities = <String, Map<String, String>>{
  'ICN': {'ko': '인천', 'en': 'Incheon', 'ja': '仁川', 'zh': '仁川', 'fr': 'Séoul Incheon', 'de': 'Seoul Incheon', 'es': 'Seúl Incheon'},
  'GMP': {'ko': '김포', 'en': 'Gimpo', 'ja': '金浦', 'zh': '金浦', 'fr': 'Séoul Gimpo', 'de': 'Seoul Gimpo', 'es': 'Seúl Gimpo'},
  'CJU': {'ko': '제주', 'en': 'Jeju', 'ja': '済州', 'zh': '济州', 'fr': 'Jeju', 'de': 'Jeju', 'es': 'Jeju'},
  'NRT': {'ko': '도쿄/나리타', 'en': 'Tokyo Narita', 'ja': '東京/成田', 'zh': '东京/成田', 'fr': 'Tokyo Narita', 'de': 'Tokio Narita', 'es': 'Tokio Narita'},
  'KIX': {'ko': '오사카/간사이', 'en': 'Osaka Kansai', 'ja': '大阪/関西', 'zh': '大阪/关西', 'fr': 'Osaka Kansai', 'de': 'Osaka Kansai', 'es': 'Osaka Kansai'},
};

/// 공항 도시 이름 (없으면 코드 그대로)
String airportCity(String? code, {bool english = false, String? lang}) {
  final k = lang ?? (english ? 'en' : 'ko');
  final m = _airportCities[code];
  if (m != null) return m[k] ?? m['en'] ?? code ?? '';
  final a = airports[code];
  if (a == null) return code ?? '';
  return k == 'ko' ? a.$1 : a.$2;
}
