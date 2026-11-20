// 실제 시연 구성(KE901 인천→파리)의 승무원 계정 6개 만들기 — 시연 브랜치 전용
// 프로젝트 폴더에서  dart run tool/create_demo_crew.dart
// crew01~crew06 계정을 **시연용 Supabase 프로젝트**(packages/cabin_core/lib/config.dart)의 Auth에 만들고
// (이미 있으면 로그인만 확인), 아이디·비밀번호를 저장소에 올리지 않는 두 파일에 적는다:
//   tool/.demo_crew_accounts.json  (스크립트용)
//   DEMO_CREW_ACCOUNTS.local.md    (사람이 보는 표)
// 계정만으로는 승무원이 아니다 → 이 다음에 supabase/demo/ke901_paris.sql 을 실행해야 명단·배치가 생긴다.
// Supabase Authentication에서 Confirm email이 꺼져 있어야 한다.
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cabin_core/config.dart';
import 'package:supabase/supabase.dart';

const domain = 'crew.cabincare.test';
const crew = {
  'crew01': ('김민정', 'PURSER 사무장 · 일등석 1–2열'),
  'crew02': ('김민경', 'AP 부사무장 · 프레스티지 7–12열'),
  'crew03': ('윤서영', 'YAL · 28–42열 A–D'),
  'crew04': ('장유리', 'YAR · 28–42열 E–K'),
  'crew05': ('함지윤', 'YBL · 44–57열 A–D'),
  'crew06': ('전은세', 'YBR · 44–57열 E–K'),
};

String newPassword() {
  const chars = 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final r = Random.secure();
  return List.generate(10, (_) => chars[r.nextInt(chars.length)]).join();
}

Future<void> main() async {
  final file = File('tool/.demo_crew_accounts.json');
  final saved = file.existsSync() ? Map<String, dynamic>.from(jsonDecode(file.readAsStringSync()) as Map) : <String, dynamic>{};
  for (final id in crew.keys) {
    saved[id] ??= newPassword();
  }
  file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(saved));
  print('Supabase: ${AppConfig.supabaseUrl}\n');

  var ok = 0;
  for (final id in crew.keys) {
    final c = SupabaseClient(AppConfig.supabaseUrl, AppConfig.supabaseKey,
        authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit));
    final email = '$id@$domain', pw = saved[id] as String;
    try {
      try {
        await c.auth.signInWithPassword(email: email, password: pw);
        print('✅ $id ${crew[id]!.$1} 이미 있음 (로그인 확인)');
      } on AuthException {
        final res = await c.auth.signUp(email: email, password: pw, data: {'name': crew[id]!.$1});
        if (res.user == null) throw StateError('가입 실패');
        print(res.session == null ? '⚠️ $id 만들었지만 Confirm email이 켜져 있어 로그인 불가' : '✅ $id ${crew[id]!.$1} 만듦');
      }
      ok++;
    } catch (e) {
      print('❌ $id: $e');
    } finally {
      await c.dispose();
    }
  }

  File('DEMO_CREW_ACCOUNTS.local.md').writeAsStringSync('''# 실제 시연 승무원 계정 — KE901 인천→파리 (로컬 전용, 저장소에 올리지 않음)

시연용 Supabase 프로젝트(${AppConfig.supabaseUrl})의 계정입니다. 승무원 앱에서 아래 **아이디**와 비밀번호로 로그인합니다.

| 아이디 | 비밀번호 | 이름 | 듀티 |
|---|---|---|---|
${crew.entries.map((e) => '| `${e.key}` | `${saved[e.key]}` | ${e.value.$1} | ${e.value.$2} |').join('\n')}

- 실제 로그인 이메일은 `아이디@$domain` (앱에는 아이디만 입력)
- 비밀번호는 이 파일과 `tool/.demo_crew_accounts.json`에만 있습니다
''');
  print('\n$ok / ${crew.length} 계정 준비 — 아이디·비밀번호는 DEMO_CREW_ACCOUNTS.local.md');
  exit(ok == crew.length ? 0 : 1);
}
