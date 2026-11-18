import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'l10n.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/passenger_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await L.load();
  // 로그인 상태는 supabase_flutter가 기기에 저장해 두고 다시 열면 이어서 쓴다
  await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseKey);
  runApp(PassengerApp(repo: PassengerRepository(Supabase.instance.client)));
}

class PassengerApp extends StatelessWidget {
  const PassengerApp({super.key, required this.repo});
  final PassengerRepository repo;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: L.lang,
        builder: (context, lang, _) => MaterialApp(
          title: 'CABIN CARE',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          locale: Locale(lang),
          supportedLocales: [for (final l in L.langs) Locale(l.$1)],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: AuthGate(repo: repo),
        ),
      );
}

/// 로그인했으면 내 티켓, 아니면 로그인 화면
class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.repo});
  final PassengerRepository repo;

  @override
  Widget build(BuildContext context) => StreamBuilder<AuthState>(
        stream: repo.authChanges,
        builder: (context, _) => repo.user == null ? LoginScreen(repo: repo) : HomeScreen(repo: repo),
      );
}
