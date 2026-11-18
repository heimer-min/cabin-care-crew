// 시연 타입 전환: 설정 파일을 검사하고, 승객 웹용 passenger-web/flags.js를 만든다.
//
// 프로젝트 폴더에서:  dart run tool/use_type.dart typeC
// 그다음 앱은:        flutter run --dart-define-from-file=config/types/typeC.json
//
// 앱과 웹이 같은 파일 하나(config/types/<타입>.json)에서 스위치를 받으므로
// "웹은 A, 앱은 C" 같은 엇갈림이 생기지 않는다.
import 'dart:convert';
import 'dart:io';

import 'package:cabin_care_crew/feature_flags.dart';

void main(List<String> args) {
  final dir = Directory('config/types');
  final types = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json')).map((f) => f.uri.pathSegments.last.replaceAll('.json', '')).toList()..sort();
  if (args.length != 1 || !types.contains(args.first)) {
    stderr.writeln('사용법: dart run tool/use_type.dart <타입>\n가능한 타입: ${types.join(', ')}');
    exit(64);
  }
  final name = args.first;
  final raw = jsonDecode(File('config/types/$name.json').readAsStringSync()) as Map<String, dynamic>;

  // 1) 키 검사: 모르는 키·빠진 키
  final known = {for (final s in Flags.specs) s.key};
  final unknown = raw.keys.where((k) => k != 'BUILD_TYPE' && !known.contains(k)).toList();
  final missing = known.where((k) => !raw.containsKey(k)).toList();
  final bad = raw.entries.where((e) => e.key != 'BUILD_TYPE' && e.value != 'true' && e.value != 'false').map((e) => e.key).toList();
  // 2) 조합 검사: 필요한 기능이 꺼져 있는지
  final values = {for (final k in known) k: raw[k] == 'true'};
  final problems = [
    if (unknown.isNotEmpty) '모르는 키: ${unknown.join(', ')} (lib/feature_flags.dart에 먼저 추가)',
    if (missing.isNotEmpty) '빠진 키: ${missing.join(', ')}',
    if (bad.isNotEmpty) '값은 문자열 "true"/"false"여야 함: ${bad.join(', ')}',
    ...Flags.problems(values),
  ];
  if (problems.isNotEmpty) {
    stderr.writeln('config/types/$name.json에 문제가 있습니다:\n- ${problems.join('\n- ')}');
    exit(1);
  }

  // 3) 승객 웹 설정 쓰기 (키는 웹에서 쓰기 쉬운 이름으로: FEATURE_AI_CHAT → aiChat)
  String jsKey(String k) {
    final parts = k.replaceFirst('FEATURE_', '').toLowerCase().split('_');
    return parts.first + parts.skip(1).map((p) => p[0].toUpperCase() + p.substring(1)).join();
  }

  final features = {for (final k in known) jsKey(k): values[k]};
  const enc = JsonEncoder.withIndent('  ');
  File('passenger-web/flags.js').writeAsStringSync('''// 자동 생성 파일 — 직접 고치지 말고 config/types/*.json을 고친 뒤
//   dart run tool/use_type.dart <타입>
// 을 실행하세요. (지금 구성: $name)
window.CABIN_FLAGS = {
  buildType: ${jsonEncode(raw['BUILD_TYPE'] ?? name)},
  features: ${enc.convert(features).replaceAll('\n', '\n  ')},
};
''');

  stdout.writeln('✅ 타입 "$name" 적용: passenger-web/flags.js 갱신');
  for (final s in Flags.specs) {
    stdout.writeln('   ${values[s.key]! ? '●' : '○'} ${s.label}');
  }
  stdout.writeln('\n앱 실행:  flutter run --dart-define-from-file=config/types/$name.json');
  stdout.writeln('앱 빌드:  flutter build apk --dart-define-from-file=config/types/$name.json');
  stdout.writeln('※ 웹 캐시 때문에 바뀐 구성이 안 보이면 index.html의 flags.js?v= 숫자를 올리세요.');
}
