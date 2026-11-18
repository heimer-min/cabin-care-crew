import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/material.dart';

import '../l10n.dart';
import '../services/passenger_repository.dart';
import '../widgets/common.dart';
import 'search_screen.dart';
import 'ticket_screen.dart';

/// 내 티켓 (홈) — 예정(UPCOMING)과 지난·취소(PAST)
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.repo});
  final PassengerRepository repo;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Booking>? _bookings;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    widget.repo.bookingsChanged.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.repo.bookingsChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await widget.repo.myBookings();
      if (mounted) {
        setState(() {
          _bookings = list;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final all = _bookings ?? const <Booking>[];
    final upcoming = all.where((b) => TicketState.of(b).upcoming).toList()
      ..sort((a, b) => (a.flight?.depTime ?? a.createdAt).compareTo(b.flight?.depTime ?? b.createdAt));
    final past = all.where((b) => !TicketState.of(b).upcoming).toList();
    final name = widget.repo.displayName;

    return Scaffold(
      appBar: statusBarCover(),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: EdgeInsets.zero, physics: const AlwaysScrollableScrollPhysics(), children: [
          HeroHeader(
            title: name.isEmpty ? L.t('helloNoName') : L.t('hello', {'name': name}),
            subtitle: L.t('upcomingCount', {'n': upcoming.length}),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              const LangButton(),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
                onSelected: (_) => widget.repo.signOut(),
                itemBuilder: (_) => [PopupMenuItem(value: 'logout', child: Text(L.t('logout')))],
              ),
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
        child: FilledButton(
          onPressed: () => _open(SearchScreen(repo: widget.repo)),
          child: Text(L.t('findFlights')),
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
          child: TicketCard(booking: b, onTap: () => _open(TicketScreen(repo: widget.repo, bookingId: b.id))),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (upcoming.isNotEmpty) ...[kicker(L.t('upcoming')), ...upcoming.map(card)],
      if (past.isNotEmpty) ...[const SizedBox(height: 8), kicker(L.t('past')), ...past.map(card)],
    ]);
  }
}
