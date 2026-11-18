import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';
import '../services/passenger_repository.dart';
import '../widgets/common.dart';
import 'checkout_screen.dart';

/// 좌석 선택 — 공용 좌석 배치(demoCabin), 팔린 좌석은 회색 (UI_SPEC 4.6.2)
class SeatScreen extends StatefulWidget {
  const SeatScreen({super.key, required this.repo, required this.flight, this.message});
  final PassengerRepository repo;
  final Flight flight;
  final String? message; // 결제 중 좌석이 팔려서 돌아왔을 때 안내

  @override
  State<SeatScreen> createState() => _SeatScreenState();
}

class _SeatScreenState extends State<SeatScreen> {
  Set<String>? _taken;
  String? _seat;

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
    return Scaffold(
      appBar: statusBarCover(),
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: HeroHeader(
            leading: const BackButton(color: Colors.white),
            title: L.t('pickSeat'),
            subtitle: '${f.flightNo} · ${L.date(f.flightDate)} · ${f.origin} → ${f.destination} ${L.time(f.depTime)}',
            trailing: const LangButton(),
          ),
        ),
        SliverToBoxAdapter(child: _legend()),
        if (_taken == null)
          const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())))
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
            sliver: SliverList.list(children: [for (final sec in demoCabin) ..._section(sec)]),
          ),
      ]),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(children: [
          Expanded(
            child: Text(
              _seat == null ? L.t('noSeatYet') : L.t('seatAndPrice', {'seat': _seat!, 'price': L.price(f.price ?? 0)}),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.navy),
            ),
          ),
          SizedBox(
            width: 120,
            child: FilledButton(
              onPressed: _seat == null
                  ? null
                  : () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => CheckoutScreen(repo: widget.repo, flight: f, seat: _seat!))),
              child: Text(L.t('next')),
            ),
          ),
        ]),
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

  /// 구역 하나: 이름 + 좌석 문자 줄 + 열마다 좌석 (통로는 빈 칸)
  List<Widget> _section(CabinSection sec) {
    const rowLabel = SeatGeometry.rowLabel, aisle = SeatGeometry.aisle, gap = SeatGeometry.gap;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
        child: Text(L.en ? (sec.name == '비즈니스' ? 'Business' : 'Economy') : sec.name,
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
            rowOf((l) => _seatButton('$r$l', size),
                Text('$r', textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.black45, fontWeight: FontWeight.w700))),
        ]);
      }),
    ];
  }

  Widget _seatButton(String id, double size) {
    final taken = _taken!.contains(id);
    final mine = _seat == id;
    return Semantics(
      button: true,
      label: '${L.t('seat')} $id',
      selected: mine,
      enabled: !taken,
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
          decoration: BoxDecoration(
            color: taken ? const Color(0xFFD5DCE4) : (mine ? AppColors.navy : Colors.white),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: taken ? const Color(0xFFD5DCE4) : (mine ? AppColors.navy : AppColors.line), width: mine ? 2 : 1),
          ),
          child: mine ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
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
