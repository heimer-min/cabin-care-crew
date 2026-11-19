import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';

import '../l10n.dart';
import '../services/notices.dart';
import '../services/passenger_repository.dart';
import '../widgets/common.dart';
import '../widgets/expand_route.dart';
import 'search_screen.dart';
import 'ticket_screen.dart';

/// 내 티켓 (홈) — 예정(UPCOMING)과 지난·취소(PAST)
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.repo});
  final PassengerRepository repo;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  List<Booking>? _bookings;
  bool _failed = false;
  final Map<String, void Function()> _flightWatchers = {};
  AppLifecycleState _life = AppLifecycleState.resumed;
  bool _alerting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.repo.bookingsChanged.addListener(_load);
    Notices.init(); // 결항 알림 권한 (기다리지 않음 — 화면이 먼저 뜨게)
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.repo.bookingsChanged.removeListener(_load);
    _clearWatchers();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _life = state;
    if (state == AppLifecycleState.resumed) _load();
  }

  void _clearWatchers() {
    for (final unsub in _flightWatchers.values) {
      unsub();
    }
    _flightWatchers.clear();
  }

  void _syncFlightWatchers(List<Booking> list) {
    final target = {for (final b in list) if (TicketState.showsUpcoming(b)) b.flightUid};
    for (final uid in _flightWatchers.keys.toList()) {
      if (!target.contains(uid)) _flightWatchers.remove(uid)?.call();
    }
    for (final uid in target) {
      _flightWatchers.putIfAbsent(uid, () => widget.repo.watchFlight(uid, _load));
    }
  }

  Future<void> _load() async {
    try {
      final list = await widget.repo.myBookings();
      if (mounted) {
        setState(() {
          _bookings = list;
          _failed = false;
        });
        _syncFlightWatchers(list);
        _alertCancellations(list);
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  /// 새로 결항된 티켓 알림 (v4.7): 앱이 뒤에 있으면 휴대폰 알림, 앞에 있으면 안내창. 티켓마다 한 번
  Future<void> _alertCancellations(List<Booking> list) async {
    if (_alerting) return;
    _alerting = true;
    try {
      final fresh = await Notices.unseenCancellations(list, TicketState.showsUpcoming);
      if (fresh.isEmpty || !mounted) return;
      await Notices.markSeen(fresh);
      if (_life != AppLifecycleState.resumed) {
        for (final b in fresh) {
          await Notices.show(b);
        }
        return;
      }
      for (final b in fresh) {
        if (!mounted) return;
        final open = await showDialog<bool>(
          context: context,
          builder: (d) => AlertDialog(
            icon: const Icon(Icons.warning_amber_rounded, color: kCancelRed, size: 32),
            title: Text(Notices.title(b)),
            content: Text(Notices.body(b), style: const TextStyle(height: 1.5)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(d, false), child: Text(L.t('close'))),
              FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(L.t('viewTicket'))),
            ],
          ),
        );
        if (open == true && mounted) {
          await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TicketScreen(repo: widget.repo, bookingId: b.id, initial: b)));
          _load();
          return;
        }
      }
    } finally {
      _alerting = false;
    }
  }

  /// 지난·취소 티켓을 밀어서 삭제 (확인창 뒤 서버에서 숨김, v4.7)
  Future<bool> _confirmHide(Booking b) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(L.t('hideTicket')),
        content: Text(L.t('hideAsk')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(L.t('close'))),
          TextButton(onPressed: () => Navigator.pop(d, true), child: Text(L.t('hideDo'), style: const TextStyle(color: kCancelRed))),
        ],
      ),
    );
    if (ok != true) return false;
    try {
      await widget.repo.hide(b.id);
      if (mounted) toast(context, L.t('hidden'));
      return true;
    } catch (_) {
      if (mounted) toast(context, L.t('eHide'));
      return false;
    }
  }

  Future<void> _openFrom(BuildContext from, Widget screen, {Color color = Colors.white}) async {
    await pushExpand<void>(from, screen, fromColor: color);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final all = _bookings ?? const <Booking>[];
    final upcoming = all.where(TicketState.showsUpcoming).toList()
      ..sort((a, b) => (a.flight?.depTime ?? a.createdAt).compareTo(b.flight?.depTime ?? b.createdAt));
    final past = all.where((b) => !TicketState.showsUpcoming(b)).toList();
    final name = widget.repo.displayName;

    return ValueListenableBuilder<String>(
      valueListenable: L.lang,
      builder: (context, _, _) => Scaffold(
        appBar: statusBarCover(),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: EdgeInsets.zero, physics: const AlwaysScrollableScrollPhysics(), children: [
            HeroHeader(
              title: name.isEmpty ? L.t('helloNoName') : L.t('hello', {'name': name}),
              subtitle: L.t('upcomingCount', {'n': upcoming.length}),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                const LangButton(),
                const SizedBox(width: 8),
                _LogoutButton(onConfirm: () => widget.repo.signOut()),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 110),
              child: _body(upcoming, past),
            ),
          ]),
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Builder(
            builder: (c) => FilledButton(
              onPressed: () => _openFrom(c, SearchScreen(repo: widget.repo), color: AppColors.navy),
              child: Text(L.t('findFlights')),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(List<Booking> upcoming, List<Booking> past) {
    if (_bookings == null && !_failed) {
      return const Padding(padding: EdgeInsets.only(top: 60), child: Center(child: CircularProgressIndicator()));
    }
    if (_failed) return Padding(padding: const EdgeInsets.only(top: 40), child: Text(L.t('loadFail'), textAlign: TextAlign.center));
    if (upcoming.isEmpty && past.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 50),
        child: Column(children: [
          const Icon(Icons.airplane_ticket_outlined, size: 56, color: Colors.black26),
          const SizedBox(height: 12),
          Text(L.t('noTickets'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(L.t('noTicketsDesc'), style: const TextStyle(color: Colors.black54), textAlign: TextAlign.center),
        ]),
      );
    }
    Widget kicker(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 0, 10),
          child: Text(t, style: const TextStyle(fontSize: 11, letterSpacing: 1.6, fontWeight: FontWeight.w800, color: AppColors.blue)),
        );
    Widget card(Booking b) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          // 카드 자리에서 티켓 화면이 커지며 열리고, 카드는 탑승권으로 바뀌며 날아감 (UI_SPEC 4.6 화면 전환)
          child: Hero(
            tag: ticketHeroTag(b.id),
            flightShuttleBuilder: ticketFlightShuttle,
            transitionOnUserGestures: true, // 아이폰 스와이프 뒤로 가기 중에도 카드가 이어서 바뀜
            child: Builder(
              builder: (c) => TicketCard(
                booking: b,
                onTap: () => _openFrom(c, TicketScreen(repo: widget.repo, bookingId: b.id, initial: b)),
              ),
            ),
          ),
        );
    // 지난·취소 티켓은 왼쪽으로 밀면 삭제 (UI_SPEC 4.6.3, v4.7)
    Widget removable(Booking b) => !TicketState.canHide(b)
        ? card(b)
        : Dismissible(
            key: ValueKey('hide-${b.id}'),
            direction: DismissDirection.endToStart,
            confirmDismiss: (_) => _confirmHide(b),
            onDismissed: (_) => setState(() => _bookings = _bookings?.where((x) => x.id != b.id).toList()),
            background: Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.only(right: 22),
              alignment: Alignment.centerRight,
              decoration: BoxDecoration(color: kCancelRed, borderRadius: BorderRadius.circular(18)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.delete_outline_rounded, color: Colors.white),
                const SizedBox(width: 6),
                Text(L.t('hideDo'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ]),
            ),
            child: card(b),
          );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (upcoming.isNotEmpty) ...[kicker(L.t('upcoming')), ...upcoming.map(removable)],
      if (past.isNotEmpty) ...[
        const SizedBox(height: 8),
        // 밀어서 삭제할 수 있다는 안내 (v4.8)
        Row(children: [
          Expanded(child: kicker(L.t('past'))),
          if (past.any(TicketState.canHide))
            Padding(
              padding: const EdgeInsets.only(bottom: 4, right: 4),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.swipe_left_rounded, size: 16, color: Colors.black38),
                const SizedBox(width: 4),
                Text(L.t('swipeHint'), style: const TextStyle(fontSize: 12, color: Colors.black45, fontWeight: FontWeight.w600)),
              ]),
            ),
        ]),
        ...past.map(removable),
      ],
    ]);
  }
}

/// 로그아웃 버튼: 언어 알약과 같은 유리 톤의 동그란 아이콘 버튼 (누르면 확인창)
class _LogoutButton extends StatelessWidget {
  const _LogoutButton({required this.onConfirm});
  final VoidCallback onConfirm;

  Future<void> _ask(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(L.t('logout')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(L.t('close'))),
          TextButton(onPressed: () => Navigator.pop(d, true), child: Text(L.t('logout'), style: const TextStyle(color: Color(0xFFD32F2F)))),
        ],
      ),
    );
    if (ok == true) onConfirm();
  }

  @override
  Widget build(BuildContext context) => Tooltip(
        message: L.t('logout'),
        child: Material(
          color: const Color(0x29FFFFFF),
          shape: const CircleBorder(side: BorderSide(color: Color(0x66FFFFFF))),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _ask(context),
            child: const SizedBox(width: 40, height: 40, child: Icon(Icons.logout_rounded, size: 19, color: Colors.white)),
          ),
        ),
      );
}
