import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:cabin_core/cabin_core.dart';
import '../state/request_store.dart';
import '../widgets/connection_badge.dart';
import '../widgets/request_card.dart';
import 'settings_screen.dart';

class BoardScreen extends StatefulWidget {
  const BoardScreen({super.key, required this.store});
  final RequestStore store;

  @override
  State<BoardScreen> createState() => _BoardScreenState();
}

class _BoardScreenState extends State<BoardScreen> {
  BoardFilter _filter = BoardFilter.pending;

  RequestStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    store.addListener(_showNoticeIfAny);
  }

  @override
  void dispose() {
    store.removeListener(_showNoticeIfAny);
    super.dispose();
  }

  void _showNoticeIfAny() {
    final msg = store.notice;
    if (msg == null || !mounted) return;
    store.clearNotice();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
  }

  Future<void> _changeStatus(CabinRequest r, RequestStatus to) async {
    final updated = await store.setStatus(r, to);
    if (updated == null || to != RequestStatus.done || !mounted) return;
    // 실수로 완료를 눌렀을 때 바로 되돌릴 수 있도록
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('${updated.seat} 요청을 완료했습니다'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
        persist: false,
        action: SnackBarAction(
          label: '되돌리기',
          onPressed: () => store.setStatus(updated, RequestStatus.inProgress),
        ),
      ));
  }

  @override
  Widget build(BuildContext context) {
    // 남색 헤더 위 상태바(시간·배터리) 아이콘을 흰색으로
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: _board(context),
    );
  }

  Widget _board(BuildContext context) {
    return Scaffold(
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final items = store.items(_filter);
          final now = DateTime.now();
          return Column(children: [
            _header(context),
            if (store.canViewAll && !store.unassigned) _viewToggle(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: SizedBox(
                width: double.infinity,
                child: CupertinoSlidingSegmentedControl<BoardFilter>(
                  groupValue: _filter,
                  onValueChanged: (f) {
                    if (f != null && f != _filter) HapticFeedback.selectionClick();
                    setState(() => _filter = f ?? _filter);
                  },
                  children: {
                    for (final f in BoardFilter.values)
                      f: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text('${f.label} ${store.count(f)}', style: const TextStyle(fontSize: 13)),
                      ),
                  },
                ),
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: store.reload,
                child: items.isEmpty
                    ? _empty()
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (_, i) {
                          final r = items[i];
                          return RequestCard(
                            key: ValueKey(r.id),
                            request: r,
                            now: now,
                            isFresh: store.freshIds.contains(r.id),
                            isBusy: store.busyIds.contains(r.id),
                            onTap: () => store.acknowledge(r.id),
                            onStatus: (s) => _changeStatus(r, s),
                            tag: store.needsBackup(r, now)
                                ? '지원'
                                : (store.inZone(r) ? null : store.dutyOf(r.seat)),
                            tagIsBackup: store.needsBackup(r, now),
                          );
                        },
                      ),
              ),
            ),
          ]);
        },
      ),
    );
  }

  /// 내 구역 | 전체 (사무장·부사무장만, UI_SPEC 7.3)
  Widget _viewToggle() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Row(children: [
          Text(store.viewAll ? '모든 좌석의 요청을 보는 중' : '내 구역 요청만 보는 중',
              style: const TextStyle(fontSize: 12, color: Colors.black54)),
          const Spacer(),
          CupertinoSlidingSegmentedControl<bool>(
            groupValue: store.viewAll,
            onValueChanged: (v) {
              if (v == null || v == store.viewAll) return;
              HapticFeedback.selectionClick();
              store.setViewAll(v);
            },
            children: const {
              false: Padding(padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4), child: Text('내 구역', style: TextStyle(fontSize: 12))),
              true: Padding(padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4), child: Text('전체', style: TextStyle(fontSize: 12))),
            },
          ),
        ]),
      );

  Widget _header(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.navyDark, AppColors.navyLight],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 12, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Text.rich(TextSpan(children: [
                TextSpan(text: 'CABIN CARE ', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2)),
                TextSpan(text: '✦', style: TextStyle(color: AppColors.gold)),
                TextSpan(text: '  CREW', style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 2)),
              ]), style: TextStyle(color: Colors.white, fontSize: 12)),
              const Spacer(),
              IconButton(
                tooltip: '설정',
                icon: const Icon(Icons.settings_rounded, color: Colors.white),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => SettingsScreen(store: store), fullscreenDialog: true),
                ),
              ),
            ]),
            Row(children: [
              const Text('요청 보드',
                  style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800)),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ConnectionBadge(connection: store.connection),
              ),
            ]),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(children: [
                const Icon(Icons.flight, color: Colors.white, size: 18),
                const SizedBox(width: 6),
                Text(store.unassigned ? '배치된 편 없음' : '${store.flight} · ${store.flightDateLabel}',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                if (store.crewName.isNotEmpty) ...[
                  const Text('  ·  ', style: TextStyle(color: Colors.white70)),
                  const Icon(Icons.person, color: Colors.white, size: 18),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(store.crewName,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                  ),
                ],
              ]),
            ),
            // 담당 구역은 둘째 줄 (한 줄이면 이름이 잘림, UI_SPEC 7.3)
            if (store.zoneLabel != null && !store.unassigned) ...[
              const SizedBox(height: 6),
              Row(children: [
                const Icon(Icons.event_seat_rounded, color: Colors.white, size: 18),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(store.zoneLabel!,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                ),
              ]),
            ],
            if (!store.unassigned) ...[const SizedBox(height: 10), _flightPill(context)], // 배치가 없으면 이전 편의 기체·운항 상태를 보여 주지 않음
          ]),
        ),
      ),
    );
  }

  /// 기체 번호 + 운항 상태 (누르면 설정)
  Widget _flightPill(BuildContext context) {
    final active = store.flightActive;
    final ended = store.flightInfo?.status == FlightStatus.closed; // 예정(scheduled)은 '비행 시작 전'
    final (dot, text) = active
        ? (Colors.greenAccent.shade400, '${store.tailNo} · 운항 중')
        : ended
            ? (Colors.white54, '${store.tailNo} · 비행 종료됨')
            : (const Color(0xFFFFB74D), '${store.tailNo} · 비행 시작 전 — 설정에서 비행 시작');
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => SettingsScreen(store: store), fullscreenDialog: true),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Flexible(
            child: Text(text,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
          ),
        ]),
      ),
    );
  }

  Widget _empty() {
    // 배정 모드에서 내 배치가 없음 (다른 계정으로 로그인했거나 운영 페이지에서 빠짐, v4.8)
    if (store.unassigned) {
      return ListView(children: const [
        SizedBox(height: 120),
        Icon(Icons.event_busy_rounded, size: 56, color: Colors.black38),
        SizedBox(height: 12),
        Text('배치된 운항편이 없습니다', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        SizedBox(height: 6),
        Text('운영 페이지에서 이 계정을 운항편에 배치하면\n그 편과 담당 구역이 자동으로 연결됩니다.',
            textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
      ]);
    }
    if (!store.flightActive && _filter != BoardFilter.done) {
      return ListView(children: const [
        SizedBox(height: 120),
        Icon(Icons.flight_takeoff_rounded, size: 56, color: Colors.black38),
        SizedBox(height: 12),
        Text('비행 시작 전입니다', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        SizedBox(height: 6),
        Text('설정(⚙️)에서 기체 번호·편명·출발일을 넣고\n비행 시작을 누르면 승객 요청을 받을 수 있습니다.',
            textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
      ]);
    }
    return _emptyList();
  }

  Widget _emptyList() => ListView(children: [
        const SizedBox(height: 120),
        Icon(_filter == BoardFilter.done ? Icons.check_circle_outline : Icons.inbox_outlined,
            size: 56, color: Colors.black38),
        const SizedBox(height: 12),
        Text(_filter == BoardFilter.done ? '완료된 요청이 없습니다' : '새 요청이 없습니다',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(store.canViewAll && store.viewAll
                ? '승객이 QR로 요청하면 이곳에 바로 표시됩니다.'
                : store.hasZone ? '담당 구역(${store.zoneLabel}) 요청만 표시됩니다.' : '승객이 QR로 요청하면 이곳에 바로 표시됩니다.',
            textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
      ]);
}
