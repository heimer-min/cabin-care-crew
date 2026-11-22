import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

/// 앱을 켤 때 나오는 인트로 — 마스코트 '토리' (2026-11-22, UI_SPEC 4.6-0)
///   처음 설치 후 첫 실행: 기내 문 앞에서 배꼽 인사하는 영상(10초) [first]
///   그 뒤부터: 크림색 화면 아래에서 토리가 쏙 올라와 손 흔드는 짧은 인사(약 2.6초) [hello]
/// 소리 없이 한 번 재생하고 끝나면 로그인/요청 보드로. 화면을 누르거나 [건너뛰기]를 누르면 바로 넘어간다.
/// 영상을 못 읽으면 기다리지 않고 바로 넘어간다. 바탕색은 시스템 시작 화면과 같아 끊김 없이 이어진다.
/// 화면 비율이 달라도(아이패드 등) 영상이 잘리지 않게 전체를 보이고 남는 곳은 크림색, 아래쪽 기준(토리가 아래에서 올라옴).
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key, required this.onDone, this.first = false});
  final VoidCallback onDone;
  final bool first;

  static const background = Color(0xFFF2EAD7); // 영상 바탕 크림색 (안드로이드·iOS 시작 화면과 같음)
  static const firstAsset = 'assets/intro/tori_intro.mp4';
  static const helloAsset = 'assets/intro/tori_hello.mp4';

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  late final _video = VideoPlayerController.asset(widget.first ? IntroScreen.firstAsset : IntroScreen.helloAsset);
  bool _ready = false, _done = false;
  Timer? _guard;

  @override
  void initState() {
    super.initState();
    // 무슨 일이 있어도 14초 뒤에는 넘어감 (영상 10초)
    _guard = Timer(const Duration(seconds: 14), _finish);
    _video.setVolume(0);
    _video.initialize().then((_) {
      if (!mounted) return;
      setState(() => _ready = true);
      _video.addListener(_onTick);
      _video.play();
    }).catchError((_) => _finish());
  }

  void _onTick() {
    final v = _video.value;
    if (v.isInitialized && v.duration > Duration.zero && v.position >= v.duration - const Duration(milliseconds: 120)) _finish();
  }

  void _finish() {
    if (_done) return;
    _done = true;
    _guard?.cancel();
    widget.onDone();
  }

  @override
  void dispose() {
    _guard?.cancel();
    _video.removeListener(_onTick);
    _video.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: IntroScreen.background,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _finish, // 아무 데나 누르면 건너뛰기
          child: Stack(fit: StackFit.expand, children: [
            AnimatedOpacity(
              opacity: _ready ? 1 : 0,
              duration: const Duration(milliseconds: 350),
              child: _ready
                  ? FittedBox(
                      fit: BoxFit.contain, // 잘리지 않게 전체 (남는 곳은 같은 크림색)
                      alignment: Alignment.bottomCenter,
                      child: SizedBox(width: _video.value.size.width, height: _video.value.size.height, child: VideoPlayer(_video)),
                    )
                  : const SizedBox.shrink(),
            ),
            Positioned(
              right: 16,
              bottom: bottom + 18,
              child: TextButton(
                onPressed: _finish,
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF0B2540),
                  backgroundColor: Colors.white.withValues(alpha: 0.72),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  shape: const StadiumBorder(),
                ),
                child: const Text('건너뛰기', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
