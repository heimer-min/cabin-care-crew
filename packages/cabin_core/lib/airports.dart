/// 시연 노선의 공항 (DB `airports` 표와 같은 코드, 운영 페이지는 tool/export_shared.dart로 받아 씀). [한국어 도시, 영어 도시]
const airports = <String, (String, String)>{
  'ICN': ('인천', 'Incheon'),
  'GMP': ('김포', 'Gimpo'),
  'CJU': ('제주', 'Jeju'),
  'NRT': ('도쿄/나리타', 'Tokyo Narita'),
  'KIX': ('오사카/간사이', 'Osaka Kansai'),
  'CDG': ('파리/샤를 드골', 'Paris-CDG'),
};

const _airportCities = <String, Map<String, String>>{
  'ICN': {'ko': '인천', 'en': 'Incheon', 'ja': '仁川', 'zh': '仁川', 'fr': 'Séoul Incheon', 'de': 'Seoul Incheon', 'es': 'Seúl Incheon'},
  'GMP': {'ko': '김포', 'en': 'Gimpo', 'ja': '金浦', 'zh': '金浦', 'fr': 'Séoul Gimpo', 'de': 'Seoul Gimpo', 'es': 'Seúl Gimpo'},
  'CJU': {'ko': '제주', 'en': 'Jeju', 'ja': '済州', 'zh': '济州', 'fr': 'Jeju', 'de': 'Jeju', 'es': 'Jeju'},
  'NRT': {'ko': '도쿄/나리타', 'en': 'Tokyo Narita', 'ja': '東京/成田', 'zh': '东京/成田', 'fr': 'Tokyo Narita', 'de': 'Tokio Narita', 'es': 'Tokio Narita'},
  'KIX': {'ko': '오사카/간사이', 'en': 'Osaka Kansai', 'ja': '大阪/関西', 'zh': '大阪/关西', 'fr': 'Osaka Kansai', 'de': 'Osaka Kansai', 'es': 'Osaka Kansai'},
  'CDG': {'ko': '파리/샤를 드골', 'en': 'Paris-CDG', 'ja': 'パリ/シャルル・ド・ゴール', 'zh': '巴黎/戴高乐', 'fr': 'Paris-Charles de Gaulle', 'de': 'Paris-Charles de Gaulle', 'es': 'París-Charles de Gaulle'},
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

/// 공항 현지 시각 (시연 브랜치, UI_SPEC 7.5) — 폰 시간대와 상관없이 그 공항의 벽시계 시각.
/// 돌려주는 값의 hour·minute·day가 공항 현지 값이다(UTC로 표시한 '벽시계'). 모르는 공항이면 폰 시각 그대로.
/// 시차: 한국·일본 +9(서머타임 없음), 파리(유럽 중부) 겨울 +1 · 여름 +2 (3월 마지막 일요일 01:00 UTC ~ 10월 마지막 일요일 01:00 UTC)
DateTime? airportClock(DateTime? t, String? code) {
  if (t == null) return null;
  final u = t.toUtc();
  final offset = switch (code) {
    'ICN' || 'GMP' || 'CJU' || 'NRT' || 'KIX' => 9,
    'CDG' => _euSummer(u) ? 2 : 1,
    _ => null,
  };
  if (offset == null) return t.toLocal();
  return u.add(Duration(hours: offset));
}

bool _euSummer(DateTime u) {
  DateTime lastSunday(int month) {
    var d = DateTime.utc(u.year, month + 1, 0); // 그 달 마지막 날
    while (d.weekday != DateTime.sunday) {
      d = d.subtract(const Duration(days: 1));
    }
    return DateTime.utc(d.year, d.month, d.day, 1);
  }

  return !u.isBefore(lastSunday(3)) && u.isBefore(lastSunday(10));
}
