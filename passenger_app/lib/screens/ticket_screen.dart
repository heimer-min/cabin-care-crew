import 'dart:math' as math;

import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n.dart';
import '../services/passenger_repository.dart';
import '../widgets/boarding_pass.dart';
import '../widgets/common.dart';
import '../widgets/expand_route.dart';
import '../widgets/holo_ticket.dart';
import '../widgets/premium_pass.dart';
import 'rebook_screen.dart';
import 'service_screen.dart';

/// 티켓 상세 — 탑승권 카드, 기내 서비스 요청·내 요청(실시간), 예약 취소 (UI_SPEC 4.6.2)
class TicketScreen extends StatefulWidget {
  const TicketScreen({super.key, required this.repo, required this.bookingId, this.justIssued = false, this.initial});
  final PassengerRepository repo;
  final String bookingId;
  final Booking? initial; // 홈 카드에서 열 때 미리 보여 줄 값 (탑승권이 바로 있어야 카드가 이어서 날아감)
  final bool justIssued; // 방금 결제해서 발급됨 → 위에 초록 안내

  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> {
  Booking? _b;
  bool _failed = false;
  bool _busy = false;
  List<CabinRequest> _requests = const [];
  Set<String> _hiddenDone = const {};
  bool _myOpen = false;
  void Function()? _unwatchFlight, _unwatchRequests;

  /// (시연 브랜치) 좌석 QR로 들어온 화면 (UI_SPEC 7.5)
  bool get _qr => widget.repo.qr != null;

  String get _hiddenKey => 'cabin-care-hidden-done:${widget.bookingId}';
  List<CabinRequest> get _visibleRequests => _requests.where((r) => !_hiddenDone.contains(r.id)).toList();

  @override
  void initState() {
    super.initState();
    _b = widget.initial;
    _loadHidden();
    _load().then((_) {
      final b = _b;
      if (b == null || !mounted) return;
      // 승무원이 비행을 시작·종료하면 버튼이 바로 열리고 닫히도록, 요청 상태도 실시간으로
      _unwatchFlight = widget.repo.watchFlight(b.flightUid, _load);
      _unwatchRequests = widget.repo.watchRequests(b.id, _loadRequests);
    });
  }

  Future<void> _loadHidden() async {
    final p = await SharedPreferences.getInstance();
    final ids = p.getStringList(_hiddenKey) ?? const <String>[];
    if (mounted) setState(() => _hiddenDone = ids.toSet());
  }

  Future<void> _clearDone() async {
    final done = _visibleRequests.where((r) => r.status == RequestStatus.done).map((r) => r.id).toList();
    if (done.isEmpty) return;
    final next = {..._hiddenDone, ...done};
    setState(() {
      _hiddenDone = next;
      if (_visibleRequests.length <= 1) _myOpen = false;
    });
    await (await SharedPreferences.getInstance()).setStringList(_hiddenKey, next.toList());
  }

  @override
  void dispose() {
    _unwatchFlight?.call();
    _unwatchRequests?.call();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final b = await widget.repo.bookingById(widget.bookingId);
      if (mounted) setState(() => _b = b);
      // QR 모드: 비행 시작·종료 때 요청 목록도 다시 (필터를 건 실시간 구독엔 삭제 알림이 오지 않음)
      if (_qr) _loadRequests();
    } catch (_) {
      if (mounted && _b == null) setState(() => _failed = true);
    }
  }

  Future<void> _loadRequests() async {
    try {
      final r = await widget.repo.myRequests(widget.bookingId);
      if (mounted) setState(() => _requests = r);
    } catch (_) {}
  }

  Future<void> _openService(BuildContext from) async {
    final sent = await pushExpand<bool>(from, ServiceScreen(repo: widget.repo, booking: _b!), fromColor: AppColors.navy);
    if (sent == true && mounted) {
      toast(context, L.t('sent'));
      _loadRequests();
    }
  }

  /// '결항된 KE901 11/19 (목)에서 변경된 예약입니다.' / 승객이 바꿨으면 'KE901 11/19 (목)에서 변경한 예약입니다.'
  Widget _rebookedNote(String fromId, {bool voluntary = false}) {
    final m = RegExp(r'^(.+)-(\d{4})(\d{2})(\d{2})$').firstMatch(fromId);
    final label = m == null ? fromId : '${m.group(1)} ${L.date(DateTime(int.parse(m.group(2)!), int.parse(m.group(3)!), int.parse(m.group(4)!)))}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(L.t(voluntary ? 'changedNote' : 'rebookedNote', {'flight': label}), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: Colors.black54)),
    );
  }

  Future<void> _openRebook(BuildContext from) async {
    final done = await pushExpand<String>(from, RebookScreen(repo: widget.repo, booking: _b!), fromColor: AppColors.navy);
    if (done == null || !mounted) return;
    toast(context, done);
    await _load();
  }

  /// 지난·취소·결항 티켓을 내 티켓에서 삭제 (서버에는 남음, v4.7)
  Future<void> _hide() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(L.t('hideTicket')),
        content: Text(L.t('hideAsk')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(L.t('close'))),
          TextButton(onPressed: () => Navigator.pop(d, true), child: Text(L.t('hideDo'), style: const TextStyle(color: kCancelRed))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repo.hide(_b!.id);
      if (!mounted) return;
      toast(context, L.t('hidden'));
      Navigator.of(context).pop();
    } catch (_) {
      if (mounted) toast(context, L.t('eHide'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelRequest(CabinRequest r) async {
    final title = _reqTitle(r);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        content: Text(L.t('cancelReqAsk', {'x': title})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(L.t('close'))),
          TextButton(onPressed: () => Navigator.pop(d, true), child: Text(L.t('yes'), style: const TextStyle(color: Color(0xFFD32F2F)))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final done = await widget.repo.cancelRequest(r.id);
      if (!mounted) return;
      if (!done) toast(context, L.t('eCancelLate'));
      _loadRequests();
    } catch (_) {
      if (mounted) toast(context, L.t('eSend'));
    }
  }

  /// '커피 ×2 · 담요' / 한 가지면 '음료 및 다과 · 커피 ×2'
  static String _reqTitle(CabinRequest r) {
    String q(int n) => n > 1 ? ' ×$n' : '';
    if (r.isMulti) return r.lines.map((l) => '${L.item(l.item)}${q(l.quantity)}').join(' · ');
    final l = r.lines.first;
    return '${L.svc(l.category).$1} · ${L.item(l.item)}${q(l.quantity)}';
  }

  Future<void> _cancel() async {
    final b = _b!, f = b.flight!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(L.t('cancelAsk')),
        content: Text('${f.flightNo} · ${L.date(f.flightDate)} · ${L.t('seat')} ${b.seat}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(L.t('close'))),
          TextButton(onPressed: () => Navigator.pop(d, true), child: Text(L.t('cancelBooking'), style: const TextStyle(color: Color(0xFFD32F2F)))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await widget.repo.cancel(b.id);
      if (!mounted) return;
      toast(context, L.t('cancelled'));
      await _load();
    } catch (_) {
      if (mounted) toast(context, L.t('eCancel'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_qr) return _qrScreen(context); // (시연 브랜치) 좌석 QR 화면 — UI_SPEC 7.5
    final b = _b;
    final darkBar = SystemUiOverlayStyle.dark.copyWith(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
    );
    return ValueListenableBuilder<String>(
      valueListenable: L.lang,
      builder: (context, _, _) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: darkBar,
        child: Scaffold(
          appBar: _qr
              ? statusBarCover()
              : AppBar(
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  scrolledUnderElevation: 0,
                  systemOverlayStyle: darkBar, // 밝은 배경 위 상태 표시줄 아이콘은 항상 어둡게
                ),
          body: b == null
              ? Center(child: _failed ? Text(L.t('loadFail')) : const CircularProgressIndicator())
              : Column(children: [
                  // QR 모드: 내 티켓 홈과 같은 남색 헤더 + 언어 알약 (뒤로 가기 없음, UI_SPEC 7.5)
                  if (_qr)
                    HeroHeader(
                      title: b.passengerName.isEmpty ? L.t('helloNoName') : L.t('hello', {'name': b.passengerName}),
                      subtitle: '${b.flight?.flightNo ?? ''} · ${L.t('seat')} ${b.seat}',
                      trailing: const LangButton(),
                    ),
                  Expanded(
                    child: ListView(padding: EdgeInsets.fromLTRB(16, _qr ? 18 : 0, 16, 32), children: [
                  if (widget.justIssued) _issuedBanner(b),
                  if (b.rebookedFrom != null) _rebookedNote(b.rebookedFrom!, voluntary: b.rebookKind == 'change'),
                  if (b.flight != null && b.flight!.delayed && TicketState.of(b) == TicketState.scheduled) _delayBanner(b.flight!),
                  if (TicketState.departsSoon(b) case final left?) _soonBanner(left),
                  // 탑승권 카드: 스위치가 켜져 있으면 기울이면 빛나는 홀로 티켓으로 교체 (UI_SPEC 4.6.4)
                  Hero(
                    tag: ticketHeroTag(b.id),
                    flightShuttleBuilder: ticketFlightShuttle,
            transitionOnUserGestures: true, // 아이폰 스와이프 뒤로 가기 중에도 카드가 이어서 바뀜
                    child: Flags.holoTicket ? HoloTicket(booking: b) : BoardingPass(booking: b),
                  ),
                  const SizedBox(height: 18),
                  _service(b),
                  // 출발 전 예정 티켓: 같은 구간 다른 편으로 변경 (v4.7) — 결항은 위 서비스 자리에 [다른 편으로 변경]
                  if (!_qr && TicketState.canChange(b)) ...[
                    const SizedBox(height: 18),
                    Builder(
                      builder: (c) => OutlinedButton.icon(
                        onPressed: _busy ? null : () => _openRebook(c),
                        icon: const Icon(Icons.swap_horiz_rounded, size: 20),
                        label: Text(L.t('changeBooking')),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          foregroundColor: AppColors.navy,
                          side: const BorderSide(color: AppColors.line),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ),
                  ],
                  if (!_qr && (TicketState.of(b) == TicketState.scheduled || TicketState.of(b) == TicketState.flightCancelled)) ...[
                    const SizedBox(height: 10),
                    Center(
                      child: TextButton(
                        onPressed: _busy ? null : _cancel,
                        child: Text(L.t('cancelBooking'), style: const TextStyle(color: Color(0xFFD32F2F), decoration: TextDecoration.underline)),
                      ),
                    ),
                  ],
                  if (!_qr && TicketState.canHide(b)) ...[
                    const SizedBox(height: 6),
                    Center(
                      child: TextButton.icon(
                        onPressed: _busy ? null : _hide,
                        icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.black45),
                        label: Text(L.t('hideTicket'), style: const TextStyle(color: Colors.black54)),
                      ),
                    ),
                  ],
                ]),
                  ),
                ]),
        ),
      ),
    );
  }

  /// 지연 안내: '출발이 09:00에서 09:30(으)로 늦어졌습니다.' (v4.7)
  Widget _delayBanner(Flight f) => _note(
        Icons.schedule_rounded,
        '${L.t('delayed', {'m': L.duration(f.delay)})} · ${L.t('delayNote', {'from': L.time(f.schedDepTime), 'to': L.time(f.depTime)})}',
        kDelayOrange,
        const Color(0xFFFFF4E3),
      );

  /// 2시간 안 출발 (v4.7)
  Widget _soonBanner(Duration left) => _note(Icons.flight_takeoff_rounded, L.t('soon', {'t': L.duration(left)}), kSoonBlue, const Color(0xFFEAF3FA));

  Widget _note(IconData icon, String text, Color fg, Color bg) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: fg.withValues(alpha: 0.35))),
        child: Row(children: [
          Icon(icon, size: 20, color: fg),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: fg, fontWeight: FontWeight.w800, height: 1.4))),
        ]),
      );

  Widget _issuedBanner(Booking b) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0xFFEAF6EE), borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          const Icon(Icons.check_circle_rounded, color: Color(0xFF21653F)),
          const SizedBox(width: 10),
          Expanded(
            child: Text('${L.t('issued')}\n${L.t('pnr')} ${b.pnr}',
                style: const TextStyle(color: Color(0xFF21653F), fontWeight: FontWeight.w800, height: 1.5)),
          ),
        ]),
      );


  /// 기내 서비스 요청: 운항 중일 때만 (요청 화면은 C단계)
  Widget _service(Booking b) {
    final st = TicketState.of(b);
    final note = switch (st) {
      TicketState.active => null,
      TicketState.scheduled => L.t('serviceLater'),
      TicketState.cancelled => L.t('serviceCancelled'),
      TicketState.closed => L.t('serviceEnded'),
      TicketState.flightCancelled => L.t('serviceFlightCancelled'),
    };
    // 결항: 서비스 버튼 자리에 [다른 편으로 변경] (아래 '예약 취소' 링크와 함께)
    if (st == TicketState.flightCancelled) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(note!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Color(0xFFC62828), fontWeight: FontWeight.w700, height: 1.5)),
        const SizedBox(height: 10),
        Builder(builder: (c) => FilledButton(onPressed: _busy ? null : () => _openRebook(c), child: Text(L.t('rebook')))),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Builder(
        builder: (c) => FilledButton(onPressed: st == TicketState.active ? () => _openService(c) : null, child: Text(L.t('service'))),
      ),
      if (note != null) ...[
        const SizedBox(height: 8),
        Text(note, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: Colors.black54, height: 1.5)),
      ],
      if (_visibleRequests.isNotEmpty) ...[const SizedBox(height: 18), _myRequests()],
    ]);
  }

  /// 이 티켓으로 보낸 요청 (상태는 승무원이 바꾸면 실시간, 최근 1건 + 더 보기/완료 정리)
  Widget _myRequests() {
    final visible = _visibleRequests;
    final hasDone = visible.any((r) => r.status == RequestStatus.done);
    final shown = _myOpen ? visible : visible.take(1).toList();
    final restCount = visible.length - 1;

    Widget itemRow(CabinRequest r) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_reqTitle(r), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                Text('${L.clock(r.createdAt)}${r.handledBy != null ? ' · ${L.t('by')} ${r.handledBy}' : ''}',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF7A8A9B))),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: r.status.background, borderRadius: BorderRadius.circular(20)),
                child: Text(L.status(r.status), style: TextStyle(color: r.status.color, fontSize: 11, fontWeight: FontWeight.w800)),
              ),
              if (r.status == RequestStatus.pending)
                GestureDetector(
                  onTap: () => _cancelRequest(r),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(L.t('cancelReq'), style: const TextStyle(fontSize: 12, color: Color(0xFF8A6116), decoration: TextDecoration.underline)),
                  ),
                ),
            ]),
          ]),
        );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: const Color(0xFFF9FBFD), borderRadius: BorderRadius.circular(15), border: Border.all(color: AppColors.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text(L.t('myRequests'), style: const TextStyle(fontSize: 11, letterSpacing: 1.6, fontWeight: FontWeight.w800, color: AppColors.blue)),
          const Spacer(),
          if (hasDone)
            GestureDetector(
              onTap: _clearDone,
              child: Text(L.t('clearDone'), style: const TextStyle(fontSize: 12, color: Color(0xFF68798B), decoration: TextDecoration.underline)),
            ),
        ]),
        for (final r in shown) itemRow(r),
        if (restCount > 0) ...[
          const Divider(height: 16),
          Center(
            child: TextButton(
              onPressed: () => setState(() => _myOpen = !_myOpen),
              style: TextButton.styleFrom(minimumSize: Size.zero, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4)),
              child: Text(
                _myOpen ? L.t('moreOpen') : L.t('moreClosed', {'n': restCount}),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.blue),
              ),
            ),
          ),
        ],
      ]),
    );
  }

  // ---------- (시연 브랜치) 좌석 QR 화면: 배너 + 화면에 꽉 차는 탑승권 + 아래 안내 (UI_SPEC 7.5) ----------
  static const _qrBg = Color(0xFF0B0F15); // 아주 짙은 남색 바탕 (사용자 결정)

  Widget _qrScreen(BuildContext context) {
    final b = _b;
    final top = MediaQuery.paddingOf(context).top;
    return ValueListenableBuilder<String>(
      valueListenable: L.lang,
      builder: (context, _, _) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
        child: Scaffold(
          backgroundColor: _qrBg,
          body: LayoutBuilder(builder: (context, box) {
            final header = 58 + top;
            final area = Size(box.maxWidth, math.max(0, box.maxHeight - header));
            final lay = PassScreenRule.layout(area);
            // 첫 화면 = 배너 아래 남은 높이 그대로 (스크롤 없이 티켓 전체 + 안내). 폰 가로처럼 낮으면 티켓 크기만큼
            final firstH = lay.scroll ? lay.top + lay.ticket.height + PassScreenRule.gapBottom : area.height;
            final left = (box.maxWidth - lay.ticket.width) / 2;
            return SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _qrHeader(top),
                SizedBox(
                  height: firstH,
                  child: Stack(children: [
                    // 티켓 뒤만 살짝 밝힘 → 어두운 바탕에서 티켓이 떠 보임
                    const Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(center: Alignment(0, -0.05), radius: 0.95, colors: [Color(0xFF26292F), _qrBg], stops: [0, 0.75]),
                        ),
                      ),
                    ),
                    Positioned(
                      left: left,
                      top: lay.top,
                      width: lay.ticket.width,
                      height: lay.ticket.height,
                      child: b == null
                          ? Center(child: _failed ? Text(L.t('loadFail'), style: const TextStyle(color: Colors.white70)) : const CircularProgressIndicator())
                          : PremiumPass(booking: b, aircraftModel: widget.repo.qrAircraftModel, onRequest: _openService),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: lay.top + lay.ticket.height,
                      height: PassScreenRule.gapBottom,
                      child: Center(child: Text(L.t('holoHint'), style: const TextStyle(fontSize: 12, color: Color(0x9EFFFFFF)))),
                    ),
                  ]),
                ),
                // 아래로 스크롤하면 내 요청
                if (_visibleRequests.isNotEmpty)
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 28), child: _myRequests()),
                    ),
                  ),
              ]),
            );
          }),
        ),
      ),
    );
  }

  /// 상단 배너: CABIN CARE ✦ AIRLINE + 언어 알약 (바는 화면 전체, 안은 가운데 560)
  Widget _qrHeader(double top) => Container(
        height: 58 + top,
        padding: EdgeInsets.only(top: top),
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [AppColors.navyDark, AppColors.navyLight], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(22)),
          boxShadow: [BoxShadow(color: Color(0x14FFFFFF), offset: Offset(0, 1))],
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 16, 0),
              child: Row(children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(children: [
                      const TextSpan(text: 'CABIN CARE '),
                      const TextSpan(text: '✦', style: TextStyle(color: AppColors.gold)),
                      TextSpan(text: '  ${L.t('brandSub')}', style: const TextStyle(color: Colors.white70, letterSpacing: 1.6, fontSize: 10)),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: 2, fontSize: 13),
                  ),
                ),
                const LangButton(),
              ]),
            ),
          ),
        ),
      );
}
