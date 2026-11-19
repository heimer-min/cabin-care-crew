import 'package:flutter/material.dart';

import 'package:cabin_core/cabin_core.dart';
import '../services/assignment.dart';
import '../services/request_repository.dart' show RosterMember;
import '../state/request_store.dart';

/// 내 비행 일정 (v4.10, UI_SPEC 4.2-1) — 사원증의 [내 비행 일정]
/// 운영 페이지가 배치한 내 편(어제~7일 뒤)과, 편마다 함께 비행하는 팀원(편성 명단)을 보여 준다.
class MyScheduleScreen extends StatefulWidget {
  const MyScheduleScreen({super.key, required this.store});
  final RequestStore store;

  @override
  State<MyScheduleScreen> createState() => _MyScheduleScreenState();
}

class _MyScheduleScreenState extends State<MyScheduleScreen> {
  final Map<String, Future<List<RosterMember>>> _rosters = {};

  Future<List<RosterMember>> _roster(String uid) => _rosters.putIfAbsent(uid, () => widget.store.rosterOf(uid));

  Future<void> _refresh() async {
    _rosters.clear();
    await widget.store.refreshAssignments();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final now = DateTime.now();
    bool ended(CrewAssignment a) =>
        a.status == FlightStatus.closed || (a.status == FlightStatus.scheduled && (a.arrTime ?? a.flightDate.add(const Duration(days: 1))).isBefore(now));
    final list = store.assignments.where((a) => a.status != FlightStatus.cancelled).toList();
    final active = list.where((a) => a.status == FlightStatus.active).toList();
    final upcoming = list.where((a) => a.status == FlightStatus.scheduled && !ended(a)).toList();
    final past = list.where(ended).toList().reversed.toList();

    Widget group(String title, List<CrewAssignment> xs) => xs.isEmpty
        ? const SizedBox.shrink()
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
              child: Text(title, style: const TextStyle(fontSize: 12, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: Color(0xFF5B6C7E))),
            ),
            for (final a in xs) _FlightCard(a: a, current: a.flightUid == store.flightUid, roster: _roster(a.flightUid), me: store.crewAuth?.userId, store: store),
          ]);

    return Scaffold(
      backgroundColor: const Color(0xFFF2F4F7),
      appBar: AppBar(title: const Text('내 비행 일정'), backgroundColor: const Color(0xFFF2F4F7), scrolledUnderElevation: 0),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), physics: const AlwaysScrollableScrollPhysics(), children: [
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 80),
              child: Column(children: [
                Icon(Icons.event_busy_rounded, size: 52, color: Colors.black26),
                SizedBox(height: 10),
                Text('앞으로 7일 안에 배치된 비행이 없습니다.', textAlign: TextAlign.center, style: TextStyle(color: Colors.black54, fontWeight: FontWeight.w700)),
              ]),
            ),
          group('운항 중', active),
          group('다가오는 비행', upcoming),
          group('지난 비행', past),
        ]),
      ),
    );
  }
}

class _FlightCard extends StatelessWidget {
  const _FlightCard({required this.a, required this.current, required this.roster, required this.me, required this.store});
  final RequestStore store;
  final CrewAssignment a;
  final bool current;
  final Future<List<RosterMember>> roster;
  final String? me;

  static const _w = ['월', '화', '수', '목', '금', '토', '일'];
  static String _t(DateTime? t) => t == null ? '--:--' : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  static String _zone(int? f, int? t) => f == null || t == null ? '전체 좌석' : '$f–$t열';

  @override
  Widget build(BuildContext context) {
    final (label, fg, bg) = switch (a.status) {
      FlightStatus.scheduled => ('예정', const Color(0xFF215A8C), const Color(0xFFE3EFFA)),
      FlightStatus.active => ('운항 중', const Color(0xFF21653F), const Color(0xFFE4F4EA)),
      FlightStatus.closed => ('종료', const Color(0xFF68798B), const Color(0xFFEEF1F4)),
      FlightStatus.cancelled => ('결항', const Color(0xFFC62828), const Color(0xFFFDECEC)),
    };
    Widget pill(String s, Color f, Color b) => Container(
          margin: const EdgeInsets.only(left: 6),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: b, borderRadius: BorderRadius.circular(20)),
          child: Text(s, style: TextStyle(color: f, fontSize: 11.5, fontWeight: FontWeight.w800)),
        );
    final d = a.flightDate;
    final first = demoCabin.first.firstRow, last = demoCabin.last.lastRow;
    final z1 = a.zoneFrom ?? first, z2 = a.zoneTo ?? last;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: current ? AppColors.blue : const Color(0xFFE3E8EE), width: current ? 2 : 1),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(a.flightNo, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.navy)),
              pill(label, fg, bg),
              if (a.isPurser) pill('★ 사무장', const Color(0xFF8A6116), const Color(0xFFF6EEDC)),
              const Spacer(),
              if (current) const Text('지금 연결됨', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.blue)),
            ]),
            const SizedBox(height: 4),
            Text('${d.month}월 ${d.day}일 (${_w[d.weekday - 1]}) · ${_t(a.depTime)} → ${_t(a.arrTime)}',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.navy)),
            const SizedBox(height: 2),
            Text('${a.origin ?? '---'} ${airportCity(a.origin)} → ${a.destination ?? '---'} ${airportCity(a.destination)} · ${a.tailNo}',
                style: const TextStyle(fontSize: 13, color: Colors.black54)),
            const SizedBox(height: 10),
            Row(children: [
              const Text('내 구역', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.black54)),
              const SizedBox(width: 8),
              Text(_zone(a.zoneFrom, a.zoneTo), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.navy)),
              const SizedBox(width: 10),
              // 객실 앞(1열)~뒤(48열) 위의 내 구역
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => Stack(children: [
                    Container(height: 6, decoration: BoxDecoration(color: const Color(0xFFE3E8EE), borderRadius: BorderRadius.circular(4))),
                    Positioned(
                      left: box.maxWidth * (z1 - first) / (last - first + 1),
                      width: box.maxWidth * (z2 - z1 + 1) / (last - first + 1),
                      child: Container(height: 6, decoration: BoxDecoration(color: a.isPurser ? AppColors.gold : AppColors.blue, borderRadius: BorderRadius.circular(4))),
                    ),
                  ]),
                ),
              ),
            ]),
          ]),
        ),
        // 함께 비행하는 팀원
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: Color(0xFFF8FAFC),
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(18)),
            border: Border(top: BorderSide(color: Color(0xFFE3E8EE))),
          ),
          child: FutureBuilder<List<RosterMember>>(
            future: roster,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Padding(padding: EdgeInsets.all(6), child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))));
              }
              if (snap.hasError) return const Text('팀원 정보를 불러오지 못했습니다.', style: TextStyle(fontSize: 13, color: Colors.black54));
              final team = snap.data ?? const [];
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('함께 비행하는 팀원 ${team.length}명', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF5B6C7E))),
                const SizedBox(height: 6),
                for (final m in team)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      // 증명사진(없으면 이니셜), v4.11
                      FutureBuilder<String?>(
                        future: store.photoUrl(m.photoPath),
                        builder: (context, snap) => CircleAvatar(
                          radius: 15,
                          backgroundColor: m.isPurser ? const Color(0xFFF6EEDC) : const Color(0xFFE3EFFA),
                          foregroundImage: snap.data == null ? null : NetworkImage(snap.data!),
                          child: Text(m.name.isEmpty ? '?' : m.name.characters.first,
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: m.isPurser ? const Color(0xFF8A6116) : AppColors.navy)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(m.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                      const SizedBox(width: 6),
                      Text(m.crewId, style: const TextStyle(fontSize: 12, color: Colors.black45)),
                      if (m.isPurser) const Padding(padding: EdgeInsets.only(left: 6), child: Text('★ 사무장', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF8A6116)))),
                      if (m.userId == me)
                        Container(
                          margin: const EdgeInsets.only(left: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(8)),
                          child: const Text('나', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                        ),
                      const Spacer(),
                      Text(_zone(m.zoneFrom, m.zoneTo), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF5B6C7E))),
                    ]),
                  ),
              ]);
            },
          ),
        ),
      ]),
    );
  }
}
