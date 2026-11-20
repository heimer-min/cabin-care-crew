import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';

import '../l10n.dart';
import '../services/passenger_repository.dart';
import '../widgets/common.dart';
import 'seat_screen.dart';
import 'ticket_screen.dart';

/// 결제 정보 확인 (시연용 결제 — 카드 정보를 받지 않음)
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, required this.repo, required this.flight, required this.seat});
  final PassengerRepository repo;
  final Flight flight;
  final String seat;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  late final _name = TextEditingController(text: widget.repo.displayName);
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pay() async {
    if (_name.text.trim().isEmpty) {
      toast(context, L.t('eName'));
      return;
    }
    setState(() => _busy = true);
    try {
      final b = await widget.repo.book(widget.flight.id, widget.seat, _name.text.trim());
      if (!mounted) return;
      // 검색·좌석·결제 화면을 닫고 내 티켓 위에 발급된 티켓을 연다
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => TicketScreen(repo: widget.repo, bookingId: b.id, justIssued: true)),
        (r) => r.isFirst,
      );
    } on BookingError catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      if (e == BookingError.seatTaken) {
        // 좌석 선택으로 돌아가 다시 고르게 (팔린 좌석 새로 받아옴)
        Navigator.of(context)
          ..pop()
          ..pushReplacement(MaterialPageRoute(builder: (_) => SeatScreen(repo: widget.repo, flight: widget.flight, message: L.t('eSeatTaken'))));
      } else {
        toast(context, L.t(e == BookingError.notOpen ? 'eNotOpen' : 'ePayFail'));
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      toast(context, L.t('ePayFail'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.flight;
    Widget row(String k, String v, {bool strong = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 90, child: Text(k, style: const TextStyle(fontSize: 13, color: Colors.black54))),
            Expanded(child: Text(v, style: TextStyle(fontSize: strong ? 18 : 15, fontWeight: strong ? FontWeight.w900 : FontWeight.w700, color: AppColors.navy))),
          ]),
        );
    return ValueListenableBuilder<String>(
      valueListenable: L.lang,
      builder: (context, _, _) => Scaffold(
        appBar: statusBarCover(),
        body: ListView(padding: EdgeInsets.zero, children: [
          HeroHeader(leading: const BackButton(color: AppPalette.onHero), title: L.t('checkoutTitle')),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: const Color(0xFFF6F9FC), borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.line)),
                child: Column(children: [
                  row(L.t('flightNo'), f.flightNo),
                  row(L.t('dateLabel'), L.date(f.flightDate)),
                  row(L.t('route'), '${f.origin} ${airportCity(f.origin, lang: L.lang.value)} ${L.time(f.depTime)}  →  ${f.destination} ${airportCity(f.destination, lang: L.lang.value)} ${L.time(f.arrTime)}'),
                  row(L.t('seat'), widget.seat),
                  const Divider(height: 20),
                  row(L.t('amount'), L.price(f.priceFor(widget.seat)), strong: true),
                ]),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(labelText: L.t('passenger'), border: const OutlineInputBorder(), filled: true, fillColor: Colors.white),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0xFFFFF8E9), borderRadius: BorderRadius.circular(12)),
                child: Text(L.t('demoPay'), style: const TextStyle(color: Color(0xFF735626), fontSize: 12.5, height: 1.6)),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _busy ? null : _pay,
                child: Text(L.t(_busy ? 'paying' : 'pay')),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
