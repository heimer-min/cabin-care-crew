import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n.dart';
import '../services/passenger_repository.dart';
import 'common.dart';

/// (시연 브랜치) 기내 서비스 요청 화면 맨 위 '내 요청' — 보낸 요청과 처리 단계(접수됨·준비 중·완료) (UI_SPEC 7.5)
/// 승무원이 상태를 바꾸면 실시간으로 바뀐다. 좌석 QR은 **이번 비행이 시작된 뒤** 보낸 요청만 보이고,
/// 비행이 끝나면(운항 중이 아니면) 비워진다 → 비행 시작·종료 때마다 초기화.
class MyRequestsPanel extends StatefulWidget {
  const MyRequestsPanel({super.key, required this.repo, required this.booking});
  final PassengerRepository repo;
  final Booking booking;

  @override
  State<MyRequestsPanel> createState() => _MyRequestsPanelState();
}

class _MyRequestsPanelState extends State<MyRequestsPanel> {
  List<CabinRequest> _requests = const [];
  Set<String> _hiddenDone = const {};
  bool _open = false;
  void Function()? _unwatchRequests, _unwatchFlight;

  String get _hiddenKey => 'cabin-care-hidden-done:${widget.booking.id}'; // 티켓 화면과 같은 키
  List<CabinRequest> get _visible => _requests.where((r) => !_hiddenDone.contains(r.id)).toList();

  @override
  void initState() {
    super.initState();
    _loadHidden();
    _load();
    final b = widget.booking;
    _unwatchRequests = widget.repo.watchRequests(b.id, _load);
    // 비행 시작·종료: 운항편 상태를 다시 읽고 목록을 다시 (끝나면 빈 목록, 필터 구독엔 삭제 알림이 오지 않음)
    _unwatchFlight = widget.repo.watchFlight(b.flightUid, () async {
      try {
        await widget.repo.bookingById(b.id);
      } catch (_) {}
      _load();
    });
  }

  @override
  void dispose() {
    _unwatchRequests?.call();
    _unwatchFlight?.call();
    super.dispose();
  }

  Future<void> _loadHidden() async {
    final p = await SharedPreferences.getInstance();
    final ids = p.getStringList(_hiddenKey) ?? const <String>[];
    if (mounted) setState(() => _hiddenDone = ids.toSet());
  }

  Future<void> _load() async {
    try {
      final r = await widget.repo.myRequests(widget.booking.id);
      if (mounted) setState(() => _requests = r);
    } catch (_) {}
  }

  Future<void> _clearDone() async {
    final done = _visible.where((r) => r.status == RequestStatus.done).map((r) => r.id).toList();
    if (done.isEmpty) return;
    final next = {..._hiddenDone, ...done};
    setState(() => _hiddenDone = next);
    await (await SharedPreferences.getInstance()).setStringList(_hiddenKey, next.toList());
  }

  /// '커피 ×2 · 담요' / 한 가지면 '음료 및 다과 · 커피 ×2'
  static String _title(CabinRequest r) {
    String q(int n) => n > 1 ? ' ×$n' : '';
    if (r.isMulti) return r.lines.map((l) => '${L.item(l.item)}${q(l.quantity)}').join(' · ');
    final l = r.lines.first;
    return '${L.svc(l.category).$1} · ${L.item(l.item)}${q(l.quantity)}';
  }

  Future<void> _cancel(CabinRequest r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        content: Text(L.t('cancelReqAsk', {'x': _title(r)})),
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
      _load();
    } catch (_) {
      if (mounted) toast(context, L.t('eSend'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    if (visible.isEmpty) return const SizedBox.shrink();
    final hasDone = visible.any((r) => r.status == RequestStatus.done);
    final shown = _open ? visible : visible.take(2).toList();
    final rest = visible.length - 2;

    Widget row(CabinRequest r) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_title(r), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppPalette.ink)),
                Text('${L.clock(r.createdAt)}${r.handledBy != null ? ' · ${L.t('by')} ${r.handledBy}' : ''}',
                    style: const TextStyle(fontSize: 12, color: AppPalette.muted)),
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
                  onTap: () => _cancel(r),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(L.t('cancelReq'), style: const TextStyle(fontSize: 12, color: Color(0xFF8A6116), decoration: TextDecoration.underline)),
                  ),
                ),
            ]),
          ]),
        );

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15), border: Border.all(color: AppPalette.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text(L.t('myRequests'), style: const TextStyle(fontSize: 11, letterSpacing: 1.6, fontWeight: FontWeight.w800, color: AppColors.blue)),
          const Spacer(),
          if (hasDone)
            GestureDetector(
              onTap: _clearDone,
              child: Text(L.t('clearDone'), style: const TextStyle(fontSize: 12, color: AppPalette.muted, decoration: TextDecoration.underline)),
            ),
        ]),
        for (final r in shown) row(r),
        if (rest > 0)
          Center(
            child: TextButton(
              onPressed: () => setState(() => _open = !_open),
              style: TextButton.styleFrom(minimumSize: Size.zero, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6)),
              child: Text(_open ? L.t('moreOpen') : L.t('moreClosed', {'n': rest}),
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.blue)),
            ),
          ),
      ]),
    );
  }
}
