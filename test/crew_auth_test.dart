import 'package:cabin_care_crew/services/crew_auth.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('아이디만 넣으면 승무원 도메인을 붙이고, 대문자·공백은 정리', () {
    expect(CrewAuth.emailOf('crew01'), 'crew01@crew.cabincare.test');
    expect(CrewAuth.emailOf('  CREW02 '), 'crew02@crew.cabincare.test');
    expect(CrewAuth.emailOf('someone@example.com'), 'someone@example.com');
  });

  test('명단 정보 저장·복원', () {
    const p = CrewProfile(crewId: 'crew03', displayName: '박바다');
    final back = CrewProfile.fromJson(p.toJson());
    expect(back.crewId, 'crew03');
    expect(back.displayName, '박바다');
  });
}
