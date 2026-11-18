// AI 서버가 쓸 서비스·기내식 목록 내보내기: 프로젝트 폴더에서  dart run tool/export_catalog.dart
// 앱(공용 패키지 cabin_core)과 같은 목록을 ai-server/catalog.json 으로 쓴다 → 손으로 옮겨 적지 않음.
// 목록을 바꾸면 이 스크립트를 다시 실행해서 AI 서버에 반영할 것.
import 'dart:convert';
import 'dart:io';

import 'package:cabin_core/meal_catalog.dart';
import 'package:cabin_core/service_catalog.dart';

void main() {
  final data = {
    'services': [
      for (final c in serviceCatalog)
        {'id': c.id, 'label': c.label, 'emoji': c.emoji, 'has_qty': c.hasQty, 'items': c.items},
    ],
    'meals': [
      for (final m in mealCatalog)
        {
          'value': m.serverValue,
          'name': m.name,
          'name_en': m.en.name,
          'kind': m.kind,
          'about': m.about,
          'ingredients': m.ingredients,
          'allergens': m.allergens,
          'allergens_en': m.en.allergens,
        },
    ],
  };
  File('ai-server/catalog.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(data));
  stdout.writeln('ai-server/catalog.json: 서비스 ${serviceCatalog.length}개, 기내식 ${mealCatalog.length}개');
}
