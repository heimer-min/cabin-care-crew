import 'package:cabin_core/cabin_core.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> row({Object? items, String category = 'drink', String label = '음료 및 다과', String item = '커피', int qty = 2, String? meal}) => {
      'id': 'x',
      'created_at': '2026-11-18T03:00:00Z',
      'updated_at': '2026-11-18T03:00:00Z',
      'flight': 'ZZ901',
      'flight_uid': 'ZZ901-20261118',
      'tail_no': 'HLTEST',
      'seat': '24A',
      'category': category,
      'category_label': label,
      'item': item,
      'quantity': qty,
      'meal': meal,
      'note': null,
      'status': 'pending',
      'handled_by': null,
      'items': items,
    };

void main() {
  test('items가 없는 예전 요청은 요약 칸으로 한 줄을 만든다', () {
    final r = CabinRequest.fromJson(row());
    expect(r.isMulti, isFalse);
    expect(r.lines.single.text, '☕ 음료 및 다과 · 커피 ×2');
    expect(r.title, '음료 및 다과 · 커피 ×2');
    expect(r.emoji, '☕');
  });

  test('한 가지만 담은 새 요청은 예전과 똑같이 보인다', () {
    final r = CabinRequest.fromJson(row(items: [
      {'category': 'drink', 'category_label': '음료 및 다과', 'item': '커피', 'quantity': 2, 'meal': null},
    ]));
    expect(r.isMulti, isFalse);
    expect(r.title, '음료 및 다과 · 커피 ×2');
  });

  test('여러 가지를 담은 요청은 줄마다 보이고 제목은 개수', () {
    final r = CabinRequest.fromJson(row(
      category: 'mixed', label: '여러 요청', item: '커피 ×2 · 담요 · 알레르기 문의', qty: 1, meal: '첫 번째 식사 · 비빔밥',
      items: [
        {'category': 'drink', 'category_label': '음료 및 다과', 'item': '커피', 'quantity': 2, 'meal': null},
        {'category': 'comfort', 'category_label': '편의용품', 'item': '담요', 'quantity': 1},
        {'category': 'meal', 'category_label': '기내식 문의', 'item': '알레르기 문의', 'quantity': 1, 'meal': '첫 번째 식사 · 비빔밥'},
      ],
    ));
    expect(r.isMulti, isTrue);
    expect(r.title, '요청 3가지');
    expect(r.emoji, '📋');
    expect(r.lines.map((l) => l.text), ['☕ 음료 및 다과 · 커피 ×2', '🛏️ 편의용품 · 담요', '🍽️ 기내식 문의 · 알레르기 문의']);
    expect(r.lines[2].meal, '첫 번째 식사 · 비빔밥');
    expect(r.itemsText, '커피 ×2 · 담요 · 알레르기 문의');
  });

  test('티켓 요청은 탑승객 이름을 가진다 (QR 요청은 없음)', () {
    final qr = CabinRequest.fromJson(row());
    expect(qr.viaTicket, isFalse);
    final t = CabinRequest.fromJson({...row(), 'booking_id': 'b1', 'passenger_name': '김민준'});
    expect(t.viaTicket, isTrue);
    expect(t.passengerName, '김민준');
  });
}
