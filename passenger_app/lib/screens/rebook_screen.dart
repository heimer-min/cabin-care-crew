import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';

import '../l10n.dart';
import '../services/passenger_repository.dart';
import '../widgets/common.dart';
import '../widgets/expand_route.dart';
import 'seat_screen.dart';

/// 결항 티켓 → 다른 편으로 변경: 같은 노선의 앞으로 14일 안 예정 편 (UI_SPEC 4.6.3, v4 3단계)
/// 좌석까지 고르고 변경하면 안내 문구(String)를 돌려주며 닫힌다
class RebookScreen extends StatefulWidget {
  const RebookScreen({super.key, required this.repo, required this.booking});
  final PassengerRepository repo;
  final Booking booking;

  @override
  State<RebookScreen> createState() => _RebookScreenState();
}

class _RebookScreenState extends State<RebookScreen> {
  List<Flight>? _flights;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    widget.repo.rebookOptions(widget.booking).then((l) {
      if (mounted) setState(() => _flights = l);
    }).catchError((_) {
      if (mounted) setState(() => _failed = true);
    });
  }

  Future<void> _pick(BuildContext from, Flight f) async {
    final done = await pushExpand<String>(from, SeatScreen(repo: widget.repo, flight: f, rebook: widget.booking), radius: 16);
    if (done != null && mounted) Navigator.of(context).pop(done);
  }

  @override
  Widget build(BuildContext context) {
    final old = widget.booking.flight!;
    return ValueListenableBuilder<String>(
      valueListenable: L.lang,
      builder: (context, _, _) => Scaffold(
        appBar: statusBarCover(),
        body: ListView(padding: EdgeInsets.zero, children: [
          HeroHeader(
            leading: const BackButton(color: Colors.white),
            title: L.t('rebookTitle'),
            subtitle: L.t('rebookSub', {'route': '${old.origin} → ${old.destination}', 'flight': '${old.flightNo} ${L.date(old.flightDate)}'}),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
            child: _body(),
          ),
        ]),
      ),
    );
  }

  Widget _body() {
    if (_failed) return Text(L.t('loadFail'), textAlign: TextAlign.center);
    final list = _flights;
    if (list == null) return const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()));
    if (list.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 30),
        child: Text(L.t('rebookNone'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54, height: 1.6)),
      );
    }
    return Column(children: [
      for (final f in list)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Builder(
            builder: (c) => Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _pick(c, f),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.line)),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${f.flightNo} · ${L.date(f.flightDate)}',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.blue, letterSpacing: 0.5)),
                        const SizedBox(height: 4),
                        Text('${L.time(f.depTime)} → ${L.time(f.arrTime)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.navy)),
                      ]),
                    ),
                    Text(L.t('rebookFree'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF21653F))),
                    const Icon(Icons.chevron_right_rounded, color: Colors.black38),
                  ]),
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}
