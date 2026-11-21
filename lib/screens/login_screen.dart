import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/crew_auth.dart';
import '../state/request_store.dart';

/// 승무원 로그인 (v3.2, 스위치 FEATURE_CREW_LOGIN) — UI_SPEC 4.6-0
class CrewLoginScreen extends StatefulWidget {
  const CrewLoginScreen({super.key, required this.store});
  final RequestStore store;

  @override
  State<CrewLoginScreen> createState() => _CrewLoginScreenState();
}

class _CrewLoginScreenState extends State<CrewLoginScreen> {
  final _id = TextEditingController();
  final _pw = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _id.dispose();
    _pw.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.store.signIn(_id.text, _pw.text);
      HapticFeedback.lightImpact();
      // 성공하면 앱이 요청 보드로 바꾼다
    } on CrewLoginError catch (e) {
      setState(() => _error = switch (e) {
            CrewLoginError.empty => '아이디와 비밀번호를 입력해 주세요.',
            CrewLoginError.wrong => '아이디 또는 비밀번호가 맞지 않습니다.',
            CrewLoginError.notCrew => '승무원 계정이 아닙니다.',
            CrewLoginError.network => '연결에 실패했습니다. 네트워크를 확인해 주세요.',
          });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent), // 밝은 머리 띠 위 어두운 상태 표시줄 아이콘
      child: Scaffold(
      body: ListView(padding: EdgeInsets.zero, children: [
        Container(
          decoration: const BoxDecoration(
            gradient: AppPalette.hero,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
          ),
          padding: EdgeInsets.fromLTRB(20, top + 16, 20, 26),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(children: [
              const TextSpan(text: 'CABIN CARE '),
              BrandFace.span(size: 19), // 토끼 승무원 얼굴 (예전 ✦, UI_SPEC 7.8)
              const TextSpan(text: ' CREW', style: TextStyle(color: AppPalette.onHeroSub, fontSize: 11)),
            ]), style: const TextStyle(color: AppPalette.onHero, fontWeight: FontWeight.w800, letterSpacing: 2, fontSize: 13)),
            const SizedBox(height: 16),
            const Text('승무원 로그인', style: TextStyle(color: AppPalette.onHero, fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
            const SizedBox(height: 6),
            Text('개인 계정으로 로그인해 주세요.\n계정은 관리자에게 받으세요.', style: TextStyle(color: AppPalette.onHeroSub, fontSize: 13, height: 1.6)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          child: AutofillGroup(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(
                controller: _id,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.visiblePassword, // 소문자·숫자 입력이 편한 키보드
                autofillHints: const [AutofillHints.username],
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: '아이디', hintText: '예: crew01', border: OutlineInputBorder(), filled: true, fillColor: Colors.white),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _pw,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                onSubmitted: (_) => _login(),
                decoration: const InputDecoration(labelText: '비밀번호', border: OutlineInputBorder(), filled: true, fillColor: Colors.white),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: Color(0xFFD32F2F), fontWeight: FontWeight.w700, fontSize: 13)),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _busy ? null : _login,
                child: _busy
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: AppPalette.onPrimary))
                    : const Text('로그인'),
              ),
              const SizedBox(height: 24),
              Text(Flags.summary(), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.black38)),
            ]),
          ),
        ),
      ]),
    ),
    );
  }
}
