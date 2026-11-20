import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';

import '../l10n.dart';
import '../services/passenger_repository.dart';
import '../widgets/common.dart';
import '../widgets/expand_route.dart';
import 'seat_screen.dart';

/// 항공편 찾기 — 출발·도착 공항 + 날짜 칩, 바꾸는 즉시 목록 (UI_SPEC 4.6.2)
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, required this.repo});
  final PassengerRepository repo;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  List<Flight>? _flights;
  bool _failed = false;
  String? _from, _to;
  late DateTime _day = _dateOnly(DateTime.now());

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await widget.repo.upcomingFlights();
      if (!mounted) return;
      setState(() {
        _flights = list;
        _failed = false;
        _from ??= _origins.contains('ICN') ? 'ICN' : (_origins.isEmpty ? null : _origins.first);
        _fixTo();
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  List<String> get _origins => {for (final f in _flights ?? const <Flight>[]) f.origin!}.toList()..sort();
  List<String> _destinationsFrom(String? o) => {for (final f in _flights ?? const <Flight>[]) if (f.origin == o) f.destination!}.toList()..sort();

  /// 도착 공항이 출발 공항에서 갈 수 없는 곳이면 첫 번째로
  void _fixTo() {
    final ds = _destinationsFrom(_from);
    if (!ds.contains(_to)) _to = ds.isEmpty ? null : ds.first;
  }

  bool _canSwap() => _to != null && _destinationsFrom(_to).contains(_from);

  /// 살 수 있는 운항편: 예정 상태이고 아직 출발 전
  static bool _bookable(Flight f) => f.scheduled && (f.depTime == null || f.depTime!.isAfter(DateTime.now()));

  @override
  Widget build(BuildContext context) {
    final days = [for (var i = 0; i < 14; i++) _dateOnly(DateTime.now()).add(Duration(days: i))];
    final results = (_flights ?? const <Flight>[])
        .where((f) => f.origin == _from && f.destination == _to && _dateOnly(f.flightDate) == _day)
        .toList();

    return ValueListenableBuilder<String>(
      valueListenable: L.lang,
      builder: (context, _, _) => Scaffold(
        appBar: statusBarCover(),
        body: ListView(padding: EdgeInsets.zero, children: [
          HeroHeader(
            leading: const BackButton(color: AppPalette.onHero),
            title: L.t('whereTo'),
            bottom: _routePicker(),
          ),
          // 날짜 칩 (오늘부터 14일)
          SizedBox(
            height: 58,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              itemCount: days.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => ChoiceChip(
                label: Text(L.shortDate(days[i])),
                selected: days[i] == _day,
                onSelected: (_) => setState(() => _day = days[i]),
                selectedColor: AppColors.navy,
                labelStyle: TextStyle(color: days[i] == _day ? Colors.white : AppColors.navy, fontWeight: FontWeight.w700),
                showCheckmark: false,
              ),
            ),
          ),
          Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), child: _results(results)),
        ]),
      ),
    );
  }

  Widget _routePicker() {
    Widget box(String label, String? value, List<String> options, ValueChanged<String?> onChanged) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white24)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(color: Color(0xFFC9D8E6), fontSize: 11, fontWeight: FontWeight.w700)),
              DropdownButton<String>(
                value: value,
                isExpanded: true,
                underline: const SizedBox(),
                dropdownColor: AppColors.navy,
                iconEnabledColor: Colors.white70,
                style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800),
                items: [
                  for (final o in options)
                    DropdownMenuItem(value: o, child: Text('$o ${airportCity(o, lang: L.lang.value)}', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: onChanged,
              ),
            ]),
          ),
        );
    return Row(children: [
      box(L.t('from'), _from, _origins, (v) => setState(() {
            _from = v;
            _fixTo();
          })),
      IconButton(
        tooltip: L.t('swap'),
        onPressed: _canSwap()
            ? () => setState(() {
                  final t = _from;
                  _from = _to;
                  _to = t;
                })
            : null,
        icon: const Icon(Icons.swap_horiz_rounded),
        color: Colors.white,
        disabledColor: Colors.white30,
      ),
      box(L.t('to'), _to, _destinationsFrom(_from), (v) => setState(() => _to = v)),
    ]);
  }

  Widget _results(List<Flight> results) {
    if (_failed) return Padding(padding: const EdgeInsets.only(top: 30), child: Text(L.t('loadFail'), textAlign: TextAlign.center));
    if (_flights == null) return const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()));
    if (results.isEmpty) {
      return Padding(padding: const EdgeInsets.only(top: 40), child: Text(L.t('noFlightsDay'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)));
    }
    return Column(children: [
      for (final f in results) Padding(padding: const EdgeInsets.only(bottom: 10), child: _flightRow(f)),
    ]);
  }

  Widget _flightRow(Flight f) {
    final ok = _bookable(f);
    final dur = f.depTime != null && f.arrTime != null ? L.duration(f.arrTime!.difference(f.depTime!)) : '';
    return Opacity(
      opacity: ok ? 1 : 0.5,
      child: Builder(builder: (c) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: ok ? () => pushExpand<void>(c, SeatScreen(repo: widget.repo, flight: f), radius: 16) : null,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.line)),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(f.flightNo, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.blue, letterSpacing: 0.5)),
                  const SizedBox(height: 4),
                  Text('${L.time(f.depTime)} → ${L.time(f.arrTime)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.navy)),
                  Text(dur, style: const TextStyle(fontSize: 12, color: Colors.black54)),
                ]),
              ),
              ok
                  // 일반석 가격 + 아래 비즈니스석 가격 (v4.9)
                  ? Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(L.price(f.priceFor('30A')), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.navy)),
                      const SizedBox(height: 2),
                      Text('${L.cabin('비즈니스')} ${L.price(f.priceFor('1A'))}',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Color(0xFF8A6116))),
                    ])
                  : Text(L.t(f.cancelled ? 'sFlightCancelled' : 'soldOut'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.black54)),
              if (ok) const Icon(Icons.chevron_right_rounded, color: Colors.black38),
            ]),
          ),
        ),
      )),
    );
  }
}
