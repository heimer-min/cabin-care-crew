import 'package:cabin_care_crew/services/crew_auth.dart';
import 'package:cabin_care_crew/widgets/crew_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// 사원증 (v4.10, UI_SPEC 4.2-1)
void main() {
  Widget host(Widget child) => MaterialApp(home: Scaffold(body: Center(child: SizedBox(width: 300, child: child))));

  testWidgets('이름·직급·사번이 보이고, 카드를 끌어도 [내 비행 일정] 버튼은 눌린다', (t) async {
    var opened = 0;
    await t.pumpWidget(host(CrewBadge(
      profile: const CrewProfile(crewId: 'crew05', displayName: '정노을', rank: 'purser', qualifiedModels: ['A380'], employeeNo: 'CC-2611-0005'),
      onSchedule: () => opened++,
    )));
    expect(find.text('정노을'), findsOneWidget);
    expect(find.text('★ 사무장 · PURSER'), findsOneWidget);
    expect(find.text('CC-2611-0005'), findsNWidgets(2)); // 사번 칸 + QR 아래 (로그인 아이디가 아니라 사번)
    expect(find.text('CREW05'), findsNothing);
    expect(find.text('A380'), findsOneWidget);
    // 실제 사원증 비율 (세로 54:85.6)
    final size = t.getSize(find.byType(CrewBadge));
    expect(size.width / size.height, closeTo(54 / 85.6, 0.01));
    // 카드 끌기 → 기울어짐(변환이 단위 행렬이 아님)
    await t.drag(find.text('정노을'), const Offset(-80, 0));
    await t.pump();
    final tr = t.widget<Transform>(find.descendant(of: find.byType(CrewBadge), matching: find.byType(Transform)).first);
    expect(tr.transform.isIdentity(), isFalse);
    await t.pumpAndSettle();
    await t.tap(find.text('내 비행 일정'));
    expect(opened, 1);
  });

  testWidgets('오른쪽→왼쪽으로 끌면 오른쪽 가장자리가 들린다(가까워짐)', (t) async {
    await t.pumpWidget(host(const CrewBadge(
      profile: CrewProfile(crewId: 'crew01', displayName: '김하늘'),
      onSchedule: _noop,
      debugTilt: Offset(-1, 0),
    )));
    final tr = t.widget<Transform>(find.descendant(of: find.byType(CrewBadge), matching: find.byType(Transform)).first).transform;
    // 들린 오른쪽 끝은 가까워져 바깥으로 커지고, 내려간 왼쪽 끝은 안쪽으로 (홀로 티켓 테스트와 같은 방법)
    expect(MatrixUtils.transformPoint(tr, const Offset(150, 0)).dx, greaterThan(150));
    expect(MatrixUtils.transformPoint(tr, const Offset(-150, 0)).dx, greaterThan(-150));
  });

  // 작은 폰 ~ 태블릿 폭, 큰 글자 설정에서도 넘침(오버플로) 없이 그려지는지 (넘치면 테스트가 실패함)
  for (final w in [220.0, 260.0, 300.0, 340.0, 380.0]) {
    testWidgets('사원증 폭 ${w.toInt()} · 글자 크기 1.6배에서도 넘치지 않음', (t) async {
      await t.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: w,
                child: const CrewBadge(profile: CrewProfile(crewId: 'crew05', displayName: '정노을', rank: 'purser', qualifiedModels: ['B787-9', 'A321neo']), onSchedule: _noop),
              ),
            ),
          ),
        ),
      ));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('내 비행 일정'), findsOneWidget);
    });
  }
}

void _noop() {}
