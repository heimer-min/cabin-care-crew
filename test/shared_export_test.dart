import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/export_shared.dart';

void main() {
  test('운영 페이지의 공용 JSON(좌석 배치·공항)이 공용 패키지와 같다 — 다르면 dart run tool/export_shared.dart', () {
    sharedFiles().forEach((path, text) {
      final f = File(path);
      expect(f.existsSync(), isTrue, reason: '$path 가 없습니다');
      expect(f.readAsStringSync(), text, reason: '$path 가 공용 패키지와 다릅니다');
    });
  });
}
