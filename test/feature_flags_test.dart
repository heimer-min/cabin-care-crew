import 'dart:convert';
import 'dart:io';

import 'package:cabin_care_crew/feature_flags.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final files = Directory('config/types').listSync().whereType<File>().where((f) => f.path.endsWith('.json')).toList();

  test('기본 구성(base.json)이 있고 BUILD_TYPE이 서로 겹치지 않는다', () {
    expect(files.map((f) => f.uri.pathSegments.last), contains('base.json'));
    final types = [for (final f in files) (jsonDecode(f.readAsStringSync()) as Map)['BUILD_TYPE']];
    expect(types.toSet().length, types.length, reason: '같은 BUILD_TYPE을 가진 파일이 둘 이상');
  });

  for (final f in files) {
    test('${f.uri.pathSegments.last}: 모든 기능 키가 있고 값이 올바르며 조합 문제가 없다', () {
      final raw = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      expect(raw['BUILD_TYPE'], isA<String>());
      for (final s in Flags.specs) {
        expect(raw[s.key], anyOf('true', 'false'), reason: s.key);
      }
      final values = {for (final s in Flags.specs) s.key: raw[s.key] == 'true'};
      expect(Flags.problems(values), isEmpty);
    });
  }

  // 빌드 때 받은 값이 앱에 그대로 들어오는지 (flutter test --dart-define-from-file=config/types/typeC.json 로도 확인)
  test('지금 빌드의 스위치가 해당 타입 파일과 같다', () {
    // 파일 이름이 아니라 파일 안의 BUILD_TYPE으로 찾는다 → 타입 이름을 마음대로 바꿔도 된다
    final all = [for (final f in files) jsonDecode(f.readAsStringSync()) as Map<String, dynamic>];
    final matches = all.where((r) => r['BUILD_TYPE'] == Flags.buildType).toList();
    expect(matches, hasLength(1), reason: 'BUILD_TYPE "${Flags.buildType}"인 파일이 하나여야 함');
    final raw = matches.single;
    for (final s in Flags.specs) {
      expect(Flags.isOn(s.key), raw[s.key] == 'true', reason: s.key);
    }
    expect(Flags.summary(), startsWith(Flags.buildType == '기본' ? '기본 구성 · ' : '타입 ${Flags.buildType} · '));
    expect(Flags.problems(), isEmpty);
  });
}
