import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';
import '../services/passenger_repository.dart';
import '../widgets/boarding_pass.dart';
import '../widgets/common.dart';
import '../widgets/holo_ticket.dart';
import 'service_screen.dart';

/// 티켓 상세 — 탑승권 카드, 기내 서비스 요청·내 요청(실시간), 예약 취소 (UI_SPEC 4.6.2)
class TicketScreen extends StatefulWidget {
  const TicketScreen({super.key, required this.repo, required this.bookingId, this.justIssued = false});
  final PassengerRepository repo;
  final String bookingId;
  final bool justIssued; // 방금 결제해서 발급됨 → 위에 초록 안내

  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> {
  Booking? _b;
  bool _failed = false;
  bool _busy = false;
  List<CabinRequest> _requests = const [];
  void Function()? _unwatchFlight, _unwatchRequests;

  @override
  void initState() {
    super.initState();
    _load().then((_) {
      final b = _b;
      if (b == null || !mounted) return;
      // 승무원이 비행을 시작·종료하면 버튼이 바로 열리고 닫히도록, 요청 상태도 실시간으로
      _unwatchFlight = widget.repo.watchFlight(b.flightUid, _load);
      _unwatchRequests = widget.repo.watchRequests(b.id, _loadRequests);
    });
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

  Future<void> _openService() async {
    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ServiceScreen(repo: widget.repo, booking: _b!)),
    );
    if (sent == true && mounted) {
      toast(context, L.t('sent'));
      _loadRequests();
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
    final b = _b;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.dark, // 밝은 배경 위 상태 표시줄 아이콘은 어둡게
        actions: const [Padding(padding: EdgeInsets.only(right: 12), child: _DarkLang())],
      ),
      body: b == null
          ? Center(child: _failed ? Text(L.t('loadFail')) : const CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
              if (widget.justIssued) _issuedBanner(b),
              // 탑승권 카드: 스위치가 켜져 있으면 기울이면 빛나는 홀로 티켓으로 교체 (UI_SPEC 4.6.4)
              if (Flags.holoTicket) HoloTicket(booking: b) else BoardingPass(booking: b),
              const SizedBox(height: 18),
              _service(b),
              if (TicketState.of(b) == TicketState.scheduled) ...[
                const SizedBox(height: 18),
                Center(
                  child: TextButton(
                    onPressed: _busy ? null : _cancel,
                    child: Text(L.t('cancelBooking'), style: const TextStyle(color: Color(0xFFD32F2F), decoration: TextDecoration.underline)),
                  ),
                ),
              ],
            ]),
    );
  }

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
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FilledButton(onPressed: st == TicketState.active ? _openService : null, child: Text(L.t('service'))),
      if (note != null) ...[
        const SizedBox(height: 8),
        Text(note, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: Colors.black54, height: 1.5)),
      ],
      if (_requests.isNotEmpty) ...[const SizedBox(height: 18), _myRequests()],
    ]);
  }

  /// 이 티켓으로 보낸 요청 (상태는 승무원이 바꾸면 실시간)
  Widget _myRequests() {
    String clock(DateTime t) => L.en
        ? '${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}'
        : '${t.hour < 12 ? '오전' : '오후'} ${t.hour % 12 == 0 ? 12 : t.hour % 12}:${t.minute.toString().padLeft(2, '0')}';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: const Color(0xFFF9FBFD), borderRadius: BorderRadius.circular(15), border: Border.all(color: AppColors.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(L.t('myRequests'), style: const TextStyle(fontSize: 11, letterSpacing: 1.6, fontWeight: FontWeight.w800, color: AppColors.blue)),
        for (final r in _requests)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_reqTitle(r), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                  Text('${clock(r.createdAt)}${r.handledBy != null ? ' · ${L.t('by')} ${r.handledBy}' : ''}',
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
          ),
      ]),
    );
  }
}

/// 밝은 배경 위 언어 버튼 (남색 알약)
class _DarkLang extends StatelessWidget {
  const _DarkLang();
  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(22)),
        child: const LangButton(),
      );
}
