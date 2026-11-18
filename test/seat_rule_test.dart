import 'dart:io';

import 'package:cabin_core/cabin_core.dart';
import 'package:flutter_test/flutter_test.dart';

/// DB의 valid_seat(supabase/schema.sql)와 앱의 좌석 배치(demoCabin)가 같은지.
/// 좌석 배치를 바꾸면 SQL도 같이 바꿔야 한다는 것을 이 테스트가 알려 준다.
void main() {
  // schema.sql의 정규식을 그대로 읽어 와서 Dart로 같은 규칙을 만든다
  final sql = File('supabase/schema.sql').readAsStringSync();
  final body = RegExp(r'function public\.valid_seat\(s text\)[\s\S]*?\$\$([\s\S]*?)\$\$').firstMatch(sql)!.group(1)!;
  final patterns = RegExp(r"'(\^[^']*)'").allMatches(body).map((m) => RegExp(m.group(1)!)).toList();
  bool validSeat(String s) => patterns[0].hasMatch(s) || (patterns[1].hasMatch(s) && !patterns[2].hasMatch(s));

  final layoutSeats = {
    for (final sec in demoCabin)
      for (final r in sec.rows)
        for (final b in sec.blocks)
          for (final l in b) '$r$l',
  };

  test('schema.sql에서 valid_seat 규칙을 읽음', () {
    expect(patterns, hasLength(3), reason: 'valid_seat 모양이 바뀌면 이 테스트도 고쳐야 함');
  });

  test('좌석 배치의 모든 좌석은 DB에서도 유효', () {
    final bad = layoutSeats.where((s) => !validSeat(s)).toList();
    expect(bad, isEmpty);
  });

  test('좌석 배치에 없는 좌석은 DB에서도 거절', () {
    final candidates = [
      for (var r = 0; r <= 60; r++)
        for (final l in 'ABCDEFGHIJKL'.split('')) '$r$l',
    ];
    final extra = candidates.where((s) => validSeat(s) && !layoutSeats.contains(s)).toList();
    expect(extra, isEmpty);
  });
}
