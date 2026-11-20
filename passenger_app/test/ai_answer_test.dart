import 'package:cabin_care_passenger/services/ai_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AI 서버 답(JSON)을 요청 줄·응급 여부로 바꾼다', () {
    final a = AiAnswer.fromJson({
      'reply': 'Shall I request the following?',
      'items': [
        {'category': 'drink', 'category_label': '음료 및 다과', 'item': '생수', 'quantity': 2, 'meal': null},
        {'category': 'comfort', 'category_label': '편의용품', 'item': '안대', 'quantity': 1, 'meal': null},
      ],
      'needs_crew': false,
      'timing': {'seconds': 6.4, 'tokens_per_sec': 13.2},
    });
    expect(a.lines.map((l) => l.text), ['☕ 음료 및 다과 · 생수 ×2', '🛏️ 편의용품 · 안대']);
    expect(a.needsCrew, isFalse);
    expect(a.seconds, 6.4);
  });

  test('앞 대화는 서버 history 모양으로, 최근 8개까지 (v4.12)', () {
    final a = AiAnswer.fromJson({
      'reply': '커피 2잔을 요청할까요?',
      'items': [
        {'category': 'drink', 'category_label': '음료 및 다과', 'item': '커피', 'quantity': 2, 'meal': null},
      ],
      'needs_crew': false,
    });
    final h = aiHistory([(text: '커피 두 잔 주세요', answer: null), (text: a.reply, answer: a)]);
    expect(h, [
      {'role': 'user', 'text': '커피 두 잔 주세요'},
      {
        'role': 'assistant',
        'text': '커피 2잔을 요청할까요?',
        'needs_crew': false,
        'items': [
          {'category': 'drink', 'item': '커피', 'quantity': 2, 'meal': null},
        ],
      },
    ]);
    final many = aiHistory([for (var i = 0; i < 12; i++) (text: '물 $i', answer: null)]);
    expect(many.length, 8);
    expect(many.last['text'], '물 11');
  });

  test('응급이면 요청 줄 없이 needsCrew', () {
    final a = AiAnswer.fromJson({'reply': '즉시 승무원 호출 버튼을 눌러 주세요', 'items': [], 'needs_crew': true});
    expect(a.needsCrew, isTrue);
    expect(a.lines, isEmpty);
  });

  test('품절이라 서버가 뺀 것은 unavailable 로', () {
    final a = AiAnswer.fromJson({'reply': '담요를 요청할까요?', 'items': [], 'needs_crew': false, 'unavailable': ['커피']});
    expect(a.unavailable, ['커피']);
    expect(AiAnswer.fromJson({'reply': '', 'items': [], 'needs_crew': false}).unavailable, isEmpty);
  });
}
