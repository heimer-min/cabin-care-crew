import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n.dart';
import '../services/ai_client.dart';
import '../services/passenger_repository.dart';
import '../widgets/common.dart';
import 'service_screen.dart';

/// AI 기내 도우미 대화 (v3.3, 스위치 FEATURE_AI_CHAT) — UI_SPEC 4.6.5
/// AI는 요청 '후보'만 보여 주고, 승객이 [이대로 요청하기]를 눌러야 기존 확인·보내기 화면으로 간다.
class AiChatScreen extends StatefulWidget {
  const AiChatScreen({super.key, required this.repo, required this.ai, required this.booking});
  final PassengerRepository repo;
  final AiClient ai;
  final Booking booking;

  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _Msg {
  _Msg.user(this.text)
      : mine = true,
        answer = null,
        error = false;
  _Msg.ai(AiAnswer a)
      : mine = false,
        text = a.reply,
        answer = a,
        error = false;
  _Msg.error(this.text)
      : mine = false,
        answer = null,
        error = true;
  final bool mine, error;
  final String text;
  final AiAnswer? answer;
}

class _AiChatScreenState extends State<AiChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_Msg> _msgs = [];
  bool _waiting = false;
  AiProgress? _live; // 스트리밍 중: 트랙·도구·지금까지 흘러온 글 (UI_SPEC 4.6.5)

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _input.text).trim();
    if (text.isEmpty || _waiting) return;
    HapticFeedback.selectionClick();
    // 앞 대화(오류 말풍선 빼고) — 이번 말을 넣기 전에 만든다 (v4.12)
    final history = aiHistory([
      for (final m in _msgs)
        if (!m.error) (text: m.text, answer: m.answer),
    ]);
    setState(() {
      _msgs.add(_Msg.user(text));
      _input.clear();
      _waiting = true;
    });
    _toBottom();
    _Msg reply;
    try {
      final qr = widget.repo.qr; // 좌석 QR이면 기체·좌석으로 (로그인 없음)
      reply = _Msg.ai(await widget.ai.askStream(text,
          lang: L.lang.value, bookingId: qr == null ? widget.booking.id : null, tailNo: qr?.tail, seat: qr?.seat, history: history, onProgress: (p) {
        if (!mounted) return;
        setState(() => _live = p);
        _toBottom();
      }));
    } on AiError catch (e) {
      reply = _Msg.error(L.t(switch (e) {
        AiError.tooMany => 'aiTooMany',
        AiError.login => 'aiLogin',
        AiError.notFlying => 'aiOff',
        _ => 'aiDown',
      }));
    }
    if (!mounted) return;
    setState(() {
      _msgs.add(reply); // 마지막엔 서버가 확정한 답(done)으로 바꿔 끼움
      _waiting = false;
      _live = null;
    });
    _toBottom();
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      });

  Future<void> _request(List<RequestLine> lines) async {
    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ReviewScreen(repo: widget.repo, booking: widget.booking, lines: lines)),
    );
    if (sent == true && mounted) Navigator.of(context).pop(true); // 서비스 화면 → 티켓 화면에서 '전달됨' 안내
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    // 마지막 요청 카드만 요청할 수 있다 — 그 위의 카드는 '바뀌었습니다'로 흐리게 (v4.12)
    final lastCard = _msgs.lastIndexWhere((m) => m.answer != null && m.answer!.lines.isNotEmpty && !m.answer!.needsCrew);
    return ValueListenableBuilder<String>(
      valueListenable: L.lang,
      builder: (context, _, _) => Scaffold(
        appBar: statusBarCover(),
        body: Column(children: [
          HeroHeader(
            leading: const BackButton(color: AppPalette.onHero),
            title: L.t('aiTitle'),
            subtitle: L.t('svcSub', {'flight': b.flight?.flightNo ?? '', 'seat': b.seat}),
            figure: AiCharacter.header(), // (시연 브랜치) 토끼 승무원 (UI_SPEC 7.5)
          ),
          Expanded(
            child: ListView(controller: _scroll, padding: const EdgeInsets.fromLTRB(14, 10, 14, 10), children: [
              _aiBubble(Text(L.t('aiHello'), style: const TextStyle(fontSize: 14, height: 1.5))),
              if (_msgs.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 42, top: 2, bottom: 6),
                  child: Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final k in ['aiEx1', 'aiEx2', 'aiEx3', 'aiEx4'])
                      ActionChip(
                        label: Text(L.t(k)),
                        onPressed: () => _send(L.t(k)),
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: AppColors.line),
                      ),
                  ]),
                ),
              for (final (i, m) in _msgs.indexed) m.mine ? _userBubble(m.text) : _answer(m, replaced: i < lastCard),
              if (_waiting) _liveBubble(),
            ]),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      maxLength: 500,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: L.t('aiInput'),
                        counterText: '',
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: const BorderSide(color: AppColors.line)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _waiting ? null : _send,
                    icon: const Icon(Icons.send_rounded),
                    style: IconButton.styleFrom(backgroundColor: AppColors.navy, minimumSize: const Size(46, 46)),
                  ),
                ]),
                const SizedBox(height: 6),
                Text(L.t('aiNote'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.black45)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _userBubble(String text) => Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(left: 48, top: 6, bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: const BoxDecoration(
            color: AppColors.navy,
            borderRadius: BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16), bottomLeft: Radius.circular(16), bottomRight: Radius.circular(4)),
          ),
          child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.45)),
        ),
      );

  // (시연 브랜치) 말풍선 왼쪽에 캐릭터 얼굴, 말풍선 위 '✨ AI' 글자는 뺌 (UI_SPEC 7.5)
  Widget _aiBubble(Widget child, {Color? color}) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AiCharacter.avatar(),
          const SizedBox(width: 8),
          Flexible(child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(right: 40),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: BoxDecoration(
            color: color ?? Colors.white,
            border: Border.all(color: AppColors.line),
            borderRadius: const BorderRadius.only(topLeft: Radius.circular(4), topRight: Radius.circular(16), bottomLeft: Radius.circular(16), bottomRight: Radius.circular(16)),
          ),
          child: child,
        ),
      )),
        ]),
      );

  /// 스트리밍 중 말풍선: 일반 대화는 흘러온 글 + 커서, 그 전이나 서비스 요청은 기다림 문구(도구별)
  Widget _liveBubble() {
    final p = _live;
    if (p != null && p.text.isNotEmpty && p.tool == null) {
      return _aiBubble(Text('${_keepTogether(p.text)} ▍', style: const TextStyle(fontSize: 14, height: 1.5)));
    }
    final wait = switch (p?.tool) {
      'get_weather' => 'aiToolWeather',
      'search_news' => 'aiToolNews',
      'search_aviation_faq' => 'aiToolFaq',
      'flight_search_link' => 'aiToolFlight',
      'search_places' => 'aiToolPlaces',
      _ => 'aiThinking',
    };
    return _aiBubble(Row(mainAxisSize: MainAxisSize.min, children: [
      const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
      const SizedBox(width: 10),
      Flexible(child: Text(L.t(wait), style: const TextStyle(color: Colors.black54))),
    ]));
  }

  /// 장소 답의 가격대 '€€'·'₩₩'가 줄 끝에서 '€ / €'로 갈리지 않게 글자 사이에 줄바꿈 금지(U+2060)
  static String _keepTogether(String t) =>
      t.replaceAllMapped(RegExp(r'([€$£¥₩])(?=[€$£¥₩])'), (m) => '${m[1]}\u2060');

  /// 출처 줄: 작은 회색 '출처' + 제목(밑줄, 누르면 휴대폰 브라우저로, https만) — 날씨는 Open-Meteo 표시 조건
  /// 장소 추천은 지도 링크가 5~6개라 처음엔 3개만, [+N]을 누르면 모두 (UI_SPEC 4.6.5)
  Widget _sources(List<AiSource> list) => Padding(
        padding: const EdgeInsets.only(left: 42, right: 40, top: 0, bottom: 6),
        child: _SourceLine(list),
      );

  /// '커피' → 지금 언어의 항목 이름, '첫 번째 식사 · 비빔밥' → 메뉴 이름
  static String _offName(String v) {
    final meal = mealCatalog.where((m) => m.serverValue == v).firstOrNull;
    return meal != null ? meal.textFor(L.lang.value).name : L.item(v);
  }

  Widget _answer(_Msg m, {bool replaced = false}) {
    if (m.error) return _aiBubble(Text(m.text, style: const TextStyle(color: Colors.black54, fontSize: 13.5)), color: const Color(0xFFF2F4F7));
    final a = m.answer!;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (a.reply.isNotEmpty) _aiBubble(Text(_keepTogether(a.reply), style: const TextStyle(fontSize: 14, height: 1.5))),
      if (a.sources.isNotEmpty) _sources(a.sources),
      // 품절이라 서버가 뺀 것 — 이름은 앱이 번역 (UI_SPEC 4.6.5)
      if (a.unavailable.isNotEmpty)
        Container(
          margin: const EdgeInsets.only(left: 42, right: 40, top: 2, bottom: 8),
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
          decoration: BoxDecoration(color: const Color(0xFFFFF4E2), borderRadius: BorderRadius.circular(12)),
          child: Text(L.t('aiSoldOut', {'x': a.unavailable.map(_offName).join(', ')}),
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF8A5A00), fontWeight: FontWeight.w700, height: 1.5)),
        ),
      if (a.needsCrew)
        Container(
          margin: const EdgeInsets.only(left: 42, right: 40, top: 2, bottom: 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFFFFF1F0), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFD32F2F), width: 1.5)),
          child: Text(L.t('aiEmergency'), style: const TextStyle(color: Color(0xFFB71C1C), fontWeight: FontWeight.w800, fontSize: 14)),
        )
      else if (a.lines.isNotEmpty)
        Opacity(
          opacity: replaced ? 0.5 : 1,
          child: Container(
            margin: const EdgeInsets.only(left: 42, right: 40, top: 2, bottom: 8),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: AppColors.blue, width: 1.5)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(L.t('aiRequest'), style: const TextStyle(fontSize: 11, letterSpacing: 1.6, fontWeight: FontWeight.w800, color: AppColors.blue)),
              for (final l in a.lines) LineRow(line: l),
              const SizedBox(height: 6),
              if (replaced)
                Text(L.t('aiReplaced'), style: const TextStyle(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w600))
              else
                FilledButton(onPressed: () => _request(a.lines), child: Text(L.t('aiSendThis'))),
            ]),
          ),
        ),
    ]);
  }
}

class _SourceLine extends StatefulWidget {
  const _SourceLine(this.list);
  final List<AiSource> list;
  @override
  State<_SourceLine> createState() => _SourceLineState();
}

class _SourceLineState extends State<_SourceLine> {
  static const _first = 3;
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final all = widget.list;
    final shown = _open || all.length <= _first + 1 ? all : all.take(_first).toList();
    const link = TextStyle(fontSize: 11, color: Color(0xFF5D6E7E), decoration: TextDecoration.underline);
    return Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
      Text(L.t('aiSources'), style: const TextStyle(fontSize: 11, color: Colors.black45, fontWeight: FontWeight.w700)),
      for (final x in shown)
        x.safeUri == null
            ? Text(x.title, style: const TextStyle(fontSize: 11, color: Colors.black45))
            : InkWell(onTap: () => launchUrl(x.safeUri!, mode: LaunchMode.externalApplication), child: Text(x.title, style: link)),
      if (shown.length < all.length)
        InkWell(
          onTap: () => setState(() => _open = true),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(9), border: Border.all(color: Colors.black26)),
            child: Text('+${all.length - shown.length}', style: const TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.w700)),
          ),
        ),
    ]);
  }
}
