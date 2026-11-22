import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'l10n.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/qr_service_entry.dart';
import 'screens/ticket_screen.dart';
import 'widgets/common.dart' show TicketState;
import 'services/passenger_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // (시연 브랜치) HTML 티켓 화면이 미리 받아 두려고 숨겨서 연 것 → 엔진·코드만 받고 아무것도 하지 않음
  if (kIsWeb && Uri.base.queryParameters['warm'] == '1') return runApp(const SizedBox.shrink());
  await L.load();
  // 로그인 상태는 supabase_flutter가 기기에 저장해 두고 다시 열면 이어서 쓴다
  await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseKey);
  // (시연 브랜치) 좌석 QR(?tail=…&seat=…)로 웹에서 열리면 로그인 없이 QR 모드 (UI_SPEC 7.5)
  final qr = kIsWeb ? QrSeat.fromUri(Uri.base) : null;
  TicketState.qrMode = qr != null;
  // HTML 티켓 화면의 [기내 서비스 요청]으로 왔으면 바로 요청 화면 (UI_SPEC 7.5)
  final goService = qr != null && Uri.base.queryParameters['go'] == 'service';
  runApp(PassengerApp(repo: PassengerRepository(Supabase.instance.client, qr: qr), goService: goService));
}

class PassengerApp extends StatelessWidget {
  const PassengerApp({super.key, required this.repo, this.goService = false});
  final PassengerRepository repo;
  final bool goService;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: L.lang,
        builder: (context, lang, _) => MaterialApp(
          title: 'CABIN CARE',
          debugShowCheckedModeBanner: false,
          theme: kIsWeb ? _webTheme(buildTheme()) : buildTheme(),
          locale: Locale(lang),
          supportedLocales: [for (final l in L.langs) Locale(l.$1)],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: repo.qr == null ? AuthGate(repo: repo) : (goService ? QrServiceEntry(repo: repo) : TicketScreen(repo: repo, bookingId: 'qr')),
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

/// (시연 브랜치) 웹은 이모지를 흑백 기호 글꼴(Noto Sans Symbols)로 먼저 그려 🛎·☕·🛏가 흑백으로 보였다 →
/// 컬러 이모지 글꼴을 먼저 찾게 한다 (UI_SPEC 7.5)
ThemeData _webTheme(ThemeData t) {
  // 앱에 넣은 컬러 이모지 부분 글꼴 + 한글 글꼴(입력 중 □× 깜빡임 방지) (assets/fonts/README.md)
  const emoji = ['CabinEmoji', 'CabinKR'];
  // 버튼은 테마가 글자 모양을 따로 정하므로 거기에도 (🛎 기내 서비스 요청)
  ButtonStyle? withEmoji(ButtonStyle? b) {
    final old = b?.textStyle;
    return (b ?? const ButtonStyle()).copyWith(
      textStyle: WidgetStateProperty.resolveWith((s) => (old?.resolve(s) ?? t.textTheme.labelLarge ?? const TextStyle()).copyWith(fontFamilyFallback: emoji)),
    );
  }

  return t.copyWith(
    textTheme: t.textTheme.apply(fontFamilyFallback: emoji),
    primaryTextTheme: t.primaryTextTheme.apply(fontFamilyFallback: emoji),
    filledButtonTheme: FilledButtonThemeData(style: withEmoji(t.filledButtonTheme.style)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: withEmoji(t.outlinedButtonTheme.style)),
    textButtonTheme: TextButtonThemeData(style: withEmoji(t.textButtonTheme.style)),
    elevatedButtonTheme: ElevatedButtonThemeData(style: withEmoji(t.elevatedButtonTheme.style)),
  );
}
