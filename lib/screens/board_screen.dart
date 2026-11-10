import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/request_store.dart';
import '../theme.dart';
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
  BoardFilter _filter = BoardFilter.open;

  RequestStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    store.addListener(_showErrorIfAny);
  }

  @override
  void dispose() {
    store.removeListener(_showErrorIfAny);
    super.dispose();
  }

  void _showErrorIfAny() {
    final msg = store.errorMessage;
    if (msg == null || !mounted) return;
    store.clearError();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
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
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: SizedBox(
                width: double.infinity,
                child: CupertinoSlidingSegmentedControl<BoardFilter>(
                  groupValue: _filter,
                  onValueChanged: (f) => setState(() => _filter = f ?? _filter),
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
                            onStatus: (s) => store.setStatus(r, s),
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
            const Text('요청 보드',
                style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(children: [
                const Icon(Icons.flight, color: Colors.white, size: 18),
                const SizedBox(width: 6),
                Text(store.flight,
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
                const Spacer(),
                ConnectionBadge(connection: store.connection),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _empty() => ListView(children: [
        const SizedBox(height: 120),
        Icon(_filter == BoardFilter.done ? Icons.check_circle_outline : Icons.inbox_outlined,
            size: 56, color: Colors.black38),
        const SizedBox(height: 12),
        Text(_filter == BoardFilter.done ? '완료된 요청이 없습니다' : '새 요청이 없습니다',
            textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        const Text('승객이 QR로 요청하면 이곳에 바로 표시됩니다.',
            textAlign: TextAlign.center, style: TextStyle(color: Colors.black54)),
      ]);
}
