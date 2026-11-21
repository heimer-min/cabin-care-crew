import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';
import '../services/passenger_repository.dart';
import '../widgets/common.dart';
import '../widgets/expand_route.dart';
import 'checkout_screen.dart';

/// 좌석 선택 — 공용 좌석 배치(demoCabin), 팔린 좌석은 회색 (UI_SPEC 4.6.2)
class SeatScreen extends StatefulWidget {
  const SeatScreen({super.key, required this.repo, required this.flight, this.message, this.rebook});
  final PassengerRepository repo;
  final Flight flight;
  final String? message; // 결제 중 좌석이 팔려서 돌아왔을 때 안내
  final Booking? rebook; // 결항 티켓을 이 편으로 변경하는 중이면 그 예약 (v4 3단계) → [다음] 대신 [변경하기]

  @override
  State<SeatScreen> createState() => _SeatScreenState();
}

class _SeatScreenState extends State<SeatScreen> {
  Set<String>? _taken;
  String? _seat;
  bool _busy = false;

  /// 결항 티켓을 이 편·좌석으로 변경 → 성공하면 안내 문구를 돌려주며 닫힘
  Future<void> _rebook() async {
    final f = widget.flight, seat = _seat!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        content: Text(L.t('rebookAsk', {'flight': f.flightNo, 'date': L.date(f.flightDate), 'seat': seat})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(L.t('close'))),
          TextButton(onPressed: () => Navigator.pop(d, true), child: Text(L.t('rebookDo'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repo.rebook(widget.rebook!.id, f.id, seat);
      if (!mounted) return;
      Navigator.of(context).pop(L.t('rebookDone', {'flight': f.flightNo, 'date': L.date(f.flightDate)}));
    } on BookingError catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (e == BookingError.seatTaken) _seat = null;
      });
      toast(context, L.t(e == BookingError.seatTaken ? 'eSeatTaken' : 'eRebook'));
      if (e == BookingError.seatTaken) _load();
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      toast(context, L.t('eRebook'));
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.message != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => toast(context, widget.message!));
    }
  }

  Future<void> _load() async {
    try {
      final t = await widget.repo.takenSeats(widget.flight.id);
      if (mounted) setState(() => _taken = t);
    } catch (_) {
      if (mounted) setState(() => _taken = {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.flight;
    return ValueListenableBuilder<String>(
      valueListenable: L.lang,
      builder: (context, _, _) => Scaffold(
        appBar: statusBarCover(),
        body: CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: HeroHeader(
              leading: const BackButton(color: AppPalette.onHero),
              title: L.t('pickSeat'),
              subtitle: '${f.flightNo} · ${L.date(f.flightDate)} · ${f.origin} → ${f.destination} ${L.time(f.depTime)}',
            ),
          ),
          SliverToBoxAdapter(child: _legend()),
          if (_taken == null)
            const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())))
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
              sliver: SliverList.list(children: [
                _cabinFront(),
                for (final sec in demoCabin) ..._section(sec),
              ]),
            ),
        ]),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(children: [
            Expanded(
              child: Text(
                _seat == null
                    ? L.t('noSeatYet')
                    : widget.rebook != null
                        ? L.t('seatRebook', {'seat': '${_seat!} (${_seatType(_seat!)})'})
                        : L.t('seatAndPrice', {'seat': '${_seat!} (${_seatType(_seat!)})', 'price': L.price(f.priceFor(_seat!))}),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.navy),
              ),
            ),
            SizedBox(
              width: 120,
              child: Builder(
                builder: (c) => FilledButton(
                  onPressed: _seat == null || _busy
                      ? null
                      : widget.rebook != null
                          ? _rebook
                          : () => pushExpand<void>(c, CheckoutScreen(repo: widget.repo, flight: f, seat: _seat!), fromColor: AppColors.navy),
                  child: Text(L.t(widget.rebook != null ? 'rebookDo' : 'next')),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _legend() {
    Widget item(Color fill, Color border, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 16, height: 16, decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(4), border: Border.all(color: border))),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54)),
        ]);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Wrap(spacing: 14, runSpacing: 6, children: [
        item(Colors.white, AppColors.line, L.t('legendFree')),
        item(AppColors.navy, AppColors.navy, L.t('legendMine')),
        item(const Color(0xFFD5DCE4), const Color(0xFFD5DCE4), L.t('legendTaken')),
      ]),
    );
  }

  Widget _cabinFront() => Container(
        margin: const EdgeInsets.fromLTRB(12, 16, 12, 4),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFE9EFF5),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28), bottom: Radius.circular(8)),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(children: [
          Text(L.t('seatFront'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.navy, letterSpacing: 1.2)),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('🪟 ${L.t('seatWindow')}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.blue)),
            Text(L.t('seatAisle'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.black45)),
            Text('${L.t('seatWindow')} 🪟', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.blue)),
          ]),
        ]),
      );

  static String _seatType(String seat) {
    final m = RegExp(r'^(\d+)([A-Z])$').firstMatch(seat);
    if (m == null) return L.t('seatMiddle');
    final row = int.parse(m.group(1)!), letter = m.group(2)!;
    for (final sec in demoCabin) {
      if (row >= sec.firstRow && row <= sec.lastRow) {
        if (letter == sec.blocks.first.first || letter == sec.blocks.last.last) return L.t('seatWindow');
        if (sec.blocks.any((b) => b.first == letter || b.last == letter)) return L.t('seatAisle');
        return L.t('seatMiddle');
      }
    }
    return L.t('seatMiddle');
  }

  /// 구역 하나: 이름 + 좌석 문자 줄 + 열마다 좌석 (통로는 빈 칸)
  List<Widget> _section(CabinSection sec) {
    const rowLabel = SeatGeometry.rowLabel, aisle = SeatGeometry.aisle, gap = SeatGeometry.gap;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
        child: Text(L.cabin(sec.name),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.blue)),
      ),
      LayoutBuilder(builder: (context, c) {
        final size = SeatGeometry.seatSize(c.maxWidth);
        Widget rowOf(Widget Function(String letter) seat, Widget label) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              SizedBox(width: rowLabel, child: label),
              for (var bi = 0; bi < sec.blocks.length; bi++) ...[
                if (bi > 0) const SizedBox(width: aisle),
                for (final l in sec.blocks[bi]) Padding(padding: const EdgeInsets.all(gap / 2), child: seat(l)),
              ],
              const SizedBox(width: rowLabel),
            ]);
        return Column(children: [
          rowOf((l) => SizedBox(width: size, child: Text(l, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.black45, fontWeight: FontWeight.w700))), const SizedBox()),
          for (final r in sec.rows)
            rowOf((l) => sec.hasSeat(r, l) ? _seatButton('$r$l', l, size) : SizedBox(width: size, height: size), // 실제 배치도처럼 빠진 좌석
                Text('$r', textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.black45, fontWeight: FontWeight.w700))),
        ]);
      }),
    ];
  }

  Widget _seatButton(String id, String letter, double size) {
    // 예약 변경은 같은 좌석 등급끼리만 (v4.9, 서버 rebook_ticket과 같음)
    final otherCabin = widget.rebook != null && cabinOf(id) != cabinOf(widget.rebook!.seat);
    final taken = _taken!.contains(id) || otherCabin;
    final mine = _seat == id;
    return Semantics(
      button: true,
      label: '${L.t('seat')} $id',
      selected: mine,
      enabled: !taken,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: taken
            ? null
            : () {
                HapticFeedback.selectionClick();
                setState(() => _seat = mine ? null : id);
              },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: taken ? const Color(0xFFD5DCE4) : (mine ? AppColors.navy : Colors.white),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(8), bottom: Radius.circular(4)),
            border: Border.all(color: taken ? const Color(0xFFD5DCE4) : (mine ? AppColors.navy : AppColors.line), width: mine ? 2 : 1),
          ),
          child: mine
              ? Icon(Icons.check_rounded, size: (size * 0.55).clamp(12.0, 18.0), color: Colors.white)
              : (!taken
                  ? Text(letter, style: TextStyle(fontSize: (size * 0.36).clamp(8.5, 11.0), fontWeight: FontWeight.w700, color: Colors.black38))
                  : null),
        ),
      ),
    );
  }
}

/// 좌석 배치도 크기 계산. 한 줄 = 왼쪽 열 번호 + 좌석(+간격) × 10 + 통로 × 2 + 오른쪽 여백(열 번호와 같은 폭, 가운데 맞춤용).
/// 가장 넓은 구역(일반석 10좌석) 기준으로 정해서 비즈니스·일반석의 통로 위치를 맞춘다.
class SeatGeometry {
  static const rowLabel = 26.0, aisle = 14.0, gap = 3.0;
  static const maxSeats = 10, maxBlocks = 3;

  /// 화면 폭에 맞는 좌석 한 칸 크기 (최대 40)
  static double seatSize(double width) =>
      ((width - 1 - rowLabel * 2 - aisle * (maxBlocks - 1)) / maxSeats - gap).clamp(12.0, 40.0);

  /// 한 줄의 실제 폭 (테스트용)
  static double rowWidth(double width) => rowLabel * 2 + aisle * (maxBlocks - 1) + (seatSize(width) + gap) * maxSeats;
}
