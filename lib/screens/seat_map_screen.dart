import 'package:flutter/material.dart';

import 'package:cabin_core/cabin_core.dart';
import '../services/request_repository.dart';
import '../state/request_store.dart';
import '../widgets/plane_map.dart';

/// 구역별 색 (배치 현황 전용)
const _zoneColors = [
  Color(0xFF2F80ED), // 파랑
  Color(0xFF27AE60), // 초록
  Color(0xFFF2994A), // 주황
  Color(0xFF9B51E0), // 보라
  Color(0xFFEB5757), // 빨강
  Color(0xFF00A3A3), // 청록
];
const _noZone = PlaneMap.noZone;

/// 배치 현황: 좌석 배치도 위에 승무원별 담당 구역을 색으로 보여주고, 구역별 서비스 대응 횟수를 센다.
class SeatMapScreen extends StatelessWidget {
  const SeatMapScreen({super.key, required this.store});
  final RequestStore store;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('담당 구역 배치 현황 · ${store.flight} ${store.flightDateLabel}')),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final zones = _zones();
          final requests = store.allRequests;
          Color? colorOf(String seat) {
            for (final z in zones) {
              if (z.member.coversSeat(seat)) return z.color;
            }
            return null;
          }

          // 좌석별로 가장 급한 진행 중 요청 (접수됨 > 준비 중)
          final active = <String, RequestStatus>{};
          for (final r in requests) {
            if (r.status == RequestStatus.done) continue;
            if (active[r.seat] != RequestStatus.pending) active[r.seat] = r.status;
          }
          final unassigned = requests.where((r) => colorOf(r.seat) == null).toList();
          final allSeats = store.zoneMembers.where((c) => !c.hasZone).toList();
          final roster = store.rosterMode;

          return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
            Text(
                roster
                    ? '이 편에 배치한 승무원의 듀티와 담당 구역입니다(★ 사무장). 앱을 켜 둔 승무원은 ● 접속 중으로 표시됩니다.'
                    : '지금 앱을 켜 둔 승무원의 담당 구역입니다.',
                style: const TextStyle(fontSize: 12, color: Colors.black54)),
            const SizedBox(height: 12),
            for (final z in zones)
              _ZoneCard(
                color: z.color,
                title: _name(z.member),
                isMe: z.member.key == store.deviceId,
                online: roster ? z.member.online : null,
                range: _range(z.member),
                requests: requests.where((r) => z.member.coversSeat(r.seat)),
                // 누가 처리했는지로도 센다 (구역 요청 / 내가 처리 구별, UI_SPEC 4.3)
                handler: _name(z.member),
                all: requests,
                covers: z.member.coversSeat,
              ),
            if (unassigned.isNotEmpty || zones.isEmpty)
              _ZoneCard(color: _noZone, title: '담당 없는 좌석', range: '구역 밖', requests: unassigned),
            if (allSeats.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: Text('구역 미지정(전체 좌석): ${allSeats.map((m) => roster ? '${_name(m)}${m.online ? ' ●' : ''}' : _name(m)).join(', ')}',
                    style: const TextStyle(fontSize: 12, color: Colors.black54)),
              ),
            const SizedBox(height: 8),
            const _Legend(),
            const SizedBox(height: 16),
            // 실제 배치도처럼 비행기 한 대 (UI_SPEC 7.3)
            PlaneMap(colorOf: colorOf, active: active),
          ]);
        },
      ),
    );
  }

  /// 구역이 있는 승무원을 시작 열 순서로 정렬하고 색을 붙인다. 나는 항상 포함.
  List<({CrewMember member, Color color})> _zones() {
    final members = [...store.zoneMembers];
    if (!store.rosterMode && !members.any((m) => m.key == store.deviceId)) {
      members.add(CrewMember(key: store.deviceId, name: store.crewName, zoneFrom: store.zoneFrom, zoneTo: store.zoneTo, zoneSeats: store.zoneSeats, dutyCode: store.dutyCode));
    }
    final zoned = members.where((m) => m.hasZone).toList()
      ..sort((a, b) {
        final c = (a.zoneFrom ?? 0).compareTo(b.zoneFrom ?? 0);
        return c != 0 ? c : (a.zoneSeats ?? '').compareTo(b.zoneSeats ?? '');
      });
    return [for (var i = 0; i < zoned.length; i++) (member: zoned[i], color: _zoneColors[i % _zoneColors.length])];
  }

  static String _name(CrewMember m) => m.name.isEmpty ? '이름 없음' : m.name;

  static String _range(CrewMember m) => m.zone.label;
}

class _ZoneCard extends StatelessWidget {
  const _ZoneCard({required this.color, required this.title, required this.range, required this.requests, this.isMe = false, this.online, this.handler, this.all = const [], this.covers});

  final Color color;
  final String title;
  final String range;
  final Iterable<CabinRequest> requests;
  final bool isMe;
  final bool? online; // null = 접속 표시 안 함(명단 없는 구성)
  final String? handler; // 이 승무원 이름 (처리한 승무원과 비교) — null 이면 예전처럼 구역 건수만
  final Iterable<CabinRequest> all; // 이 편의 요청 전부
  final bool Function(String seat)? covers;

  @override
  Widget build(BuildContext context) {
    final done = requests.where((r) => r.status == RequestStatus.done).length;
    final open = requests.where((r) => r.status != RequestStatus.done).length;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border(left: BorderSide(color: color, width: 6)),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                child: Text(title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              if (isMe) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(8)),
                  child: const Text('나', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                ),
              ],
            ]),
            const SizedBox(height: 2),
            Row(children: [
              Text(range, style: TextStyle(fontSize: 13, color: color, fontWeight: FontWeight.w700)),
              if (online != null) ...[
                const SizedBox(width: 10),
                Icon(Icons.circle, size: 8, color: online! ? const Color(0xFF27AE60) : const Color(0xFFB8C2CC)),
                const SizedBox(width: 4),
                Text(online! ? '접속 중' : '앱 꺼짐',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: online! ? const Color(0xFF21653F) : Colors.black45)),
              ],
            ]),
          ]),
        ),
        if (handler == null || covers == null)
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('완료 $done건', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.navy)),
            Text('진행 $open건', style: const TextStyle(fontSize: 12, color: Colors.black54)),
          ])
        else
          _counts(),
      ]),
    );
  }

  /// 두 숫자만 (2026-11-22 정리, UI_SPEC 4.3): 처리 = 이 승무원이 직접 완료한 요청(다른 구역 지원 포함) / 대기 = 이 구역에서 아직 안 끝난 요청
  Widget _counts() {
    // 카드 이름엔 사무장 표시 ' ★'가 붙어 있어 처리자 이름(요청의 handled_by)과 비교할 땐 뺀다 (이것 때문에 본인 처리가 남의 처리로 보였음)
    final me = handler!.replaceAll(' ★', '').trim();
    final done = all.where((r) => r.status == RequestStatus.done && r.handledBy?.trim() == me).toList();
    final support = done.where((r) => !covers!(r.seat)).length;
    final waiting = requests.where((r) => r.status != RequestStatus.done).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Text.rich(TextSpan(children: [
        TextSpan(text: '처리 ${done.length}건', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.navy)),
        if (support > 0) TextSpan(text: '  지원 $support건 포함', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF21653F))),
      ])),
      Text('대기 $waiting건',
          style: TextStyle(
            fontSize: 12,
            color: waiting > 0 ? const Color(0xFFB86A00) : Colors.black45,
            fontWeight: waiting > 0 ? FontWeight.w800 : FontWeight.w500,
          )),
    ]);
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    Widget dot(Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54)),
        ]);
    return Wrap(spacing: 14, runSpacing: 6, children: [
      dot(RequestStatus.pending.color, '접수된 요청'),
      dot(RequestStatus.inProgress.color, '준비 중 요청'),
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: _noZone.withValues(alpha: 0.25),
            border: Border.all(color: _noZone),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 4),
        const Text('담당 없는 좌석', style: TextStyle(fontSize: 12, color: Colors.black54)),
      ]),
    ]);
  }
}

