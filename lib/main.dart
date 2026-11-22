import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/board_screen.dart';
import 'screens/intro_screen.dart';
import 'screens/login_screen.dart';
import 'services/alerts.dart';
import 'state/request_store.dart';
import 'package:cabin_core/cabin_core.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  await Alerts.init();
  final store = RequestStore(prefs);
  await store.restoreLogin(); // 승무원 로그인 구성이면 저장된 로그인 이어서 (아니면 아무것도 안 함)
  // 처음 설치 후 첫 실행이면 긴 인트로, 그 뒤엔 짧은 인사 (UI_SPEC 4.6-0)
  // 설정 > 앱 시작 > 시작 영상을 끄면 인트로 없이 바로 (기본 켬)
  final introOn = prefs.getBool('introOn') ?? true;
  final firstRun = !(prefs.getBool('introSeen') ?? false);
  if (firstRun && introOn) await prefs.setBool('introSeen', true);
  runApp(CabinCrewApp(store: store..start(), firstRun: firstRun, intro: introOn));
}

class CabinCrewApp extends StatefulWidget {
  const CabinCrewApp({super.key, required this.store, this.firstRun = false, this.intro = true});
  final RequestStore store;
  final bool firstRun, intro;

  @override
  State<CabinCrewApp> createState() => _CabinCrewAppState();
}

class _CabinCrewAppState extends State<CabinCrewApp> with WidgetsBindingObserver {
  late bool _intro = widget.intro; // 앱을 켤 때 한 번 인트로 영상 (UI_SPEC 4.6-0, 설정에서 끌 수 있음)

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.store.dispose();
    super.dispose();
  }

  /// 앱이 다시 화면에 나타나면 목록을 새로 받고, 끊겨 있으면 재연결
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) widget.store.resume();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cabin Crew',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('ko'),
      supportedLocales: const [Locale('ko'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // 승무원 로그인 구성에서 로그인 전이면 로그인 화면
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 450),
        child: _intro
            ? IntroScreen(key: const ValueKey('intro'), first: widget.firstRun, onDone: () => setState(() => _intro = false))
            : Flags.crewLogin
                ? ListenableBuilder(
                    listenable: widget.store,
                    builder: (_, _) => widget.store.loggedIn ? BoardScreen(store: widget.store) : CrewLoginScreen(store: widget.store),
                  )
                : BoardScreen(store: widget.store),
      ),
    );
  }
}
