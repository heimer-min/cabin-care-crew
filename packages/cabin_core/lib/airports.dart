/// 시연 노선의 공항 (supabase/seed_schedule.sql과 같은 코드). [한국어 도시, 영어 도시]
const airports = <String, (String, String)>{
  'ICN': ('인천', 'Incheon'),
  'GMP': ('김포', 'Gimpo'),
  'CJU': ('제주', 'Jeju'),
  'NRT': ('도쿄/나리타', 'Tokyo Narita'),
  'KIX': ('오사카/간사이', 'Osaka Kansai'),
};

/// 공항 도시 이름 (없으면 코드 그대로)
String airportCity(String? code, {bool english = false}) {
  final a = airports[code];
  if (a == null) return code ?? '';
  return english ? a.$2 : a.$1;
}
