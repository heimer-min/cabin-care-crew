// 운영 페이지(admin-web)가 쓸 공용 규칙 내보내기: 프로젝트 폴더에서  dart run tool/export_shared.dart
// 좌석 배치·공항 이름·Supabase 공개 설정은 공용 패키지(cabin_core)가 기준이다. 웹에 손으로 옮겨 적지 않고 이 스크립트로 JSON을 만든다.
// 공용 패키지를 바꾸면 다시 실행할 것 (test/shared_export_test.dart 가 어긋나면 알려 줌).
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

import 'package:cabin_core/airports.dart';
import 'package:cabin_core/config.dart';
import 'package:cabin_core/meal_catalog.dart';
import 'package:cabin_core/service_catalog.dart';
import 'package:cabin_core/models/cabin_layout.dart';

/// 내보낼 파일 이름 → 내용 (테스트도 이 함수를 씀)
Map<String, String> sharedFiles() {
  const enc = JsonEncoder.withIndent('  ');
  final cabin = {
    'name': 'demoCabin',
    'sections': [
      for (final s in demoCabin)
        {
          'name': s.name,
          'firstRow': s.firstRow,
          'lastRow': s.lastRow,
          'skipRows': s.skipRows.toList()..sort(),
          'blocks': s.blocks,
          if (s.missing.isNotEmpty) 'missing': {for (final e in s.missing.entries) '${e.key}': (e.value.toList()..sort())},
        },
    ],
    'totalSeats': demoCabin.fold<int>(0, (n, s) => n + s.seats.length),
  };
  final airportList = [
    for (final code in airports.keys)
      {'code': code, 'ko': airportCity(code, lang: 'ko'), 'en': airportCity(code, lang: 'en')},
  ];
  // 공개 키만 (앱과 같은 값). 비밀 키는 절대 넣지 않는다
  final supabase = {'url': AppConfig.supabaseUrl, 'key': AppConfig.supabaseKey};
  // 메뉴·서비스 제공 여부 화면용: 품절 개념이 있는 서비스(수량 있는 것)와 기내식
  final catalog = {
    'services': [
      for (final c in serviceCatalog.where((c) => c.hasQty)) {'id': c.id, 'emoji': c.emoji, 'label': c.label, 'items': c.items},
    ],
    'meals': [
      for (final m in mealCatalog) {'course': m.course, 'kind': m.kind, 'name': m.name, 'value': m.serverValue},
    ],
  };
  return {
    'admin-web/src/shared/catalog.json': '${enc.convert(catalog)}\n',
    'admin-web/src/shared/supabase.json': '${enc.convert(supabase)}\n',
    'admin-web/src/shared/cabin.json': '${enc.convert(cabin)}\n',
    'admin-web/src/shared/airports.json': '${enc.convert(airportList)}\n',
  };
}

void main() {
  sharedFiles().forEach((path, text) {
    File(path)
      ..createSync(recursive: true)
      ..writeAsStringSync(text);
    print('✅ $path');
  });
}
