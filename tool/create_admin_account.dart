// 운영 관리자 시연 계정 만들기 (v4): 프로젝트 폴더에서  dart run tool/create_admin_account.dart
// admin01 계정을 Supabase Auth에 만들고(이미 있으면 로그인만 확인),
// 아이디·비밀번호를 저장소에 올리지 않는 두 파일에 적는다:
//   tool/.admin_accounts.json   (스크립트용)
//   ADMIN_ACCOUNTS.local.md     (사람이 보는 표)
// 계정만으로는 관리자가 아니다 → supabase/migrations/20261119_ops_flights.sql 이 명단(admin_profiles)에 넣어야 운영 페이지를 쓸 수 있다.
// Supabase Authentication에서 Confirm email이 꺼져 있어야 한다.
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cabin_core/config.dart';
import 'package:supabase/supabase.dart';

const domain = 'ops.cabincare.test';
const defaultNames = {'admin01': '김운영'};

String newPassword() {
  const chars = 'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final r = Random.secure();
  return List.generate(12, (_) => chars[r.nextInt(chars.length)]).join();
}

Future<void> main() async {
  final file = File('tool/.admin_accounts.json');
  final saved = file.existsSync() ? Map<String, dynamic>.from(jsonDecode(file.readAsStringSync()) as Map) : <String, dynamic>{};
  for (final id in defaultNames.keys) {
    saved[id] ??= newPassword();
  }
  file.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(saved));

  var ok = 0;
  for (final id in defaultNames.keys) {
    final c = SupabaseClient(AppConfig.supabaseUrl, AppConfig.supabaseKey,
        authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit));
    final email = '$id@$domain', pw = saved[id] as String;
    try {
      try {
        await c.auth.signInWithPassword(email: email, password: pw);
        print('✅ $id 이미 있음 (로그인 확인)');
      } on AuthException {
        final res = await c.auth.signUp(email: email, password: pw, data: {'name': defaultNames[id]});
        if (res.user == null) throw StateError('가입 실패');
        print(res.session == null ? '⚠️ $id 만들었지만 Confirm email이 켜져 있어 로그인 불가' : '✅ $id 만듦');
      }
      ok++;
    } catch (e) {
      print('❌ $id: $e');
    } finally {
      await c.dispose();
    }
  }

  File('ADMIN_ACCOUNTS.local.md').writeAsStringSync('''# 운영 관리자 시연 계정 (로컬 전용 — 저장소에 올리지 않음)

항공사 운영 페이지(`admin-web/`)에서 아래 **아이디**와 비밀번호로 로그인합니다.

| 아이디 | 비밀번호 | 처음 이름 |
|---|---|---|
${defaultNames.entries.map((e) => '| `${e.key}` | `${saved[e.key]}` | ${e.value} |').join('\n')}

- 실제 로그인 이메일은 `아이디@$domain` (운영 페이지에는 아이디만 입력)
- 계정을 만든 뒤 SQL Editor에서 `supabase/migrations/20261119_ops_flights.sql`을 실행해야 운영 관리자 명단에 들어갑니다
- 비밀번호는 이 파일과 `tool/.admin_accounts.json`에만 있습니다
''');
  print('\n$ok / ${defaultNames.length} 계정 준비 — 아이디·비밀번호는 ADMIN_ACCOUNTS.local.md');
  exit(ok == defaultNames.length ? 0 : 1);
}
