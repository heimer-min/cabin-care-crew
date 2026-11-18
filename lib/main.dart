import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/board_screen.dart';
import 'services/alerts.dart';
import 'state/request_store.dart';
import 'package:cabin_core/cabin_core.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  await Alerts.init();
  runApp(CabinCrewApp(store: RequestStore(prefs)..start()));
}

class CabinCrewApp extends StatefulWidget {
  const CabinCrewApp({super.key, required this.store});
  final RequestStore store;

  @override
  State<CabinCrewApp> createState() => _CabinCrewAppState();
}

class _CabinCrewAppState extends State<CabinCrewApp> with WidgetsBindingObserver {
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
      home: BoardScreen(store: widget.store),
    );
  }
}
