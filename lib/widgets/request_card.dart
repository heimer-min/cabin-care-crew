import 'package:flutter/material.dart';

import '../models/cabin_request.dart';
import '../theme.dart';

class RequestCard extends StatelessWidget {
  const RequestCard({
    super.key,
    required this.request,
    required this.now,
    required this.isFresh,
    required this.isBusy,
    required this.onStatus,
  });

  final CabinRequest request;
  final DateTime now;
  final bool isFresh;
  final bool isBusy;
  final ValueChanged<RequestStatus> onStatus;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final late = r.isLate(now);
    final borderColor = isFresh ? AppColors.gold : (late ? AppColors.late : AppColors.line);
    final secondary = late ? AppColors.late : Colors.black54;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor, width: isFresh || late ? 2.5 : 1),
      ),
      child: Opacity(
        opacity: r.status == RequestStatus.done ? 0.75 : 1,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(r.seat,
                style: const TextStyle(
                    fontSize: 30, fontWeight: FontWeight.w900, color: AppColors.navy, letterSpacing: -0.5)),
            if (isFresh) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: AppColors.gold, borderRadius: BorderRadius.circular(20)),
                child: const Text('NEW',
                    style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
              ),
            ],
            const Spacer(),
            StatusBadge(status: r.status),
          ]),
          const SizedBox(height: 6),
          Text('${r.emoji} ${r.title}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          if (r.meal != null) ...[
            const SizedBox(height: 4),
            Text('🍽️ ${r.meal}', style: const TextStyle(fontSize: 14, color: Colors.black54)),
          ],
          if (r.note != null && r.note!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFFF2F4F7), borderRadius: BorderRadius.circular(10)),
              child: Text('💬 ${r.note}', style: const TextStyle(fontSize: 14)),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            '${_clock(r.createdAt)} 요청 · ${_elapsed(now.difference(r.createdAt))}'
            '${late ? ' ⏰' : ''}${r.handledBy != null ? ' · 담당 ${r.handledBy}' : ''}',
            style: TextStyle(fontSize: 12, color: secondary),
          ),
          const SizedBox(height: 12),
          _actions(),
        ]),
      ),
    );
  }

  Widget _actions() {
    if (isBusy) {
      return const SizedBox(height: 48, child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)));
    }
    Widget primary(String label, IconData icon, RequestStatus to) => Expanded(
          child: FilledButton.icon(onPressed: () => onStatus(to), icon: Icon(icon, size: 20), label: Text(label)),
        );
    Widget secondary(String label, IconData icon, RequestStatus to) => Expanded(
          child: OutlinedButton.icon(onPressed: () => onStatus(to), icon: Icon(icon, size: 20), label: Text(label)),
        );
    return Row(children: switch (request.status) {
      RequestStatus.pending => [primary('확인 · 처리 시작', Icons.pan_tool_rounded, RequestStatus.inProgress)],
      RequestStatus.inProgress => [
          secondary('되돌리기', Icons.undo_rounded, RequestStatus.pending),
          const SizedBox(width: 10),
          primary('완료', Icons.check_rounded, RequestStatus.done),
        ],
      RequestStatus.done => [secondary('다시 열기', Icons.refresh_rounded, RequestStatus.inProgress)],
    });
  }

  static String _clock(DateTime t) {
    final h = t.hour;
    final ampm = h < 12 ? '오전' : '오후';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$ampm $h12:${t.minute.toString().padLeft(2, '0')}';
  }

  static String _elapsed(Duration d) {
    final m = d.inMinutes;
    if (m < 1) return '방금';
    if (m < 60) return '$m분 전';
    return '${m ~/ 60}시간 ${m % 60}분 전';
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});
  final RequestStatus status;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: status.background,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(status.label,
            style: TextStyle(color: status.color, fontSize: 12, fontWeight: FontWeight.w800)),
      );
}
