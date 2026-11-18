import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';

import '../l10n.dart';
import '../services/passenger_repository.dart';
import '../widgets/common.dart';

/// 티켓 상세 — 탑승권 카드, 기내 서비스(C단계), 예약 취소 (UI_SPEC 4.6.2)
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final b = await widget.repo.bookingById(widget.bookingId);
      if (mounted) setState(() => _b = b);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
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
        actions: const [Padding(padding: EdgeInsets.only(right: 12), child: _DarkLang())],
      ),
      body: b == null
          ? Center(child: _failed ? Text(L.t('loadFail')) : const CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
              if (widget.justIssued) _issuedBanner(b),
              _boardingPass(b),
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

  /// 탑승권 카드 (홀로 티켓(v3.1)은 이 자리를 스위치로 바꾼다)
  Widget _boardingPass(Booking b) {
    final f = b.flight!;
    final st = TicketState.of(b);
    Widget cell(String k, String v) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(k, style: const TextStyle(color: Color(0xFFC9D8E6), fontSize: 11, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(v, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [AppColors.navyDark, AppColors.navyLight], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [BoxShadow(color: Color(0x33102B48), blurRadius: 18, offset: Offset(0, 8))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text.rich(TextSpan(children: [
            TextSpan(text: 'CABIN CARE '),
            TextSpan(text: '✦', style: TextStyle(color: AppColors.gold)),
          ]), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: 2, fontSize: 12)),
          const SizedBox(width: 8),
          Text(L.t('boardingPass'), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w800, letterSpacing: 1.4, fontSize: 10)),
          const Spacer(),
          StateBadge(st),
        ]),
        const SizedBox(height: 18),
        RouteLine(flight: f, onDark: true, size: 34),
        const SizedBox(height: 18),
        const Divider(color: Colors.white24, height: 1),
        const SizedBox(height: 14),
        Row(children: [cell(L.t('flightNo'), f.flightNo), cell(L.t('dateLabel'), L.date(f.flightDate)), cell(L.t('seat'), b.seat)]),
        const SizedBox(height: 12),
        Row(children: [cell(L.t('passenger'), b.passengerName), cell(L.t('pnr'), b.pnr)]),
      ]),
    );
  }

  /// 기내 서비스 요청: 운항 중일 때만 (요청 화면은 C단계)
  Widget _service(Booking b) {
    final st = TicketState.of(b);
    final note = switch (st) {
      TicketState.active => L.t('serviceSoon'),
      TicketState.scheduled => L.t('serviceLater'),
      TicketState.cancelled => L.t('serviceCancelled'),
      TicketState.closed => L.t('serviceEnded'),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const FilledButton(onPressed: null, child: _ServiceLabel()),
      const SizedBox(height: 8),
      Text(note, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: Colors.black54, height: 1.5)),
    ]);
  }
}

class _ServiceLabel extends StatelessWidget {
  const _ServiceLabel();
  @override
  Widget build(BuildContext context) => Text(L.t('service'));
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
