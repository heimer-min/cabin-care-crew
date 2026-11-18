import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:cabin_core/cabin_core.dart';

class RequestCard extends StatelessWidget {
  const RequestCard({
    super.key,
    required this.request,
    required this.now,
    required this.isFresh,
    required this.isBusy,
    required this.onTap,
    required this.onStatus,
  });

  final CabinRequest request;
  final DateTime now;
  final bool isFresh;
  final bool isBusy;
  final VoidCallback onTap; // 카드를 눌러 확인 → NEW 해제
  final ValueChanged<RequestStatus> onStatus;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final late = r.isLate(now);
    final borderColor = isFresh ? AppColors.gold : (late ? AppColors.late : AppColors.line);
    final secondary = late ? AppColors.late : Colors.black54;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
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
              // 고객 앱 티켓으로 보낸 요청: 🎫 탑승객 이름
              if (r.passengerName?.isNotEmpty ?? false) ...[
                const SizedBox(width: 8),
                Flexible(child: TicketBadge(name: r.passengerName!)),
              ],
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
              const SizedBox(width: 4),
              // 상세 보기 (완료된 요청은 여기서만 다시 열 수 있음)
              SizedBox(
                width: 36,
                height: 36,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  tooltip: '상세 보기',
                  icon: const Icon(Icons.more_horiz_rounded, color: Colors.black54),
                  onPressed: () {
                    onTap();
                    _showDetails(context);
                  },
                ),
              ),
            ]),
            const SizedBox(height: 6),
            Text('${r.emoji} ${r.title}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            // 여러 가지: 줄마다 '☕ 음료 및 다과 · 커피 ×2' (+ 기내식이면 '↳ 메뉴')
            if (r.isMulti)
              for (final l in r.lines) ...[
                const SizedBox(height: 4),
                Text(l.text, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                if (l.meal != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 24, top: 2),
                    child: Text('↳ ${l.meal}', style: const TextStyle(fontSize: 14, color: Colors.black54)),
                  ),
              ],
            if (!r.isMulti && r.meal != null) ...[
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
              '${late ? ' ⏰' : ''}${r.handledBy != null ? ' · 담당 ${r.handledBy}' : ''}'
              '${r.status == RequestStatus.done ? ' · 완료 ${_clock(r.updatedAt)}' : ''}',
              style: TextStyle(fontSize: 12, color: secondary),
            ),
            // 완료 카드에는 큰 버튼을 두지 않는다 (실수로 다시 열지 않도록 → 상세 보기에서 확인 후 다시 열기)
            if (r.status != RequestStatus.done || isBusy) ...[
              const SizedBox(height: 12),
              _actions(),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _actions() {
    if (isBusy) {
      return const SizedBox(height: 48, child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)));
    }
    Widget primary(String label, IconData icon, RequestStatus to) => Expanded(
          child: FilledButton.icon(onPressed: () => _press(to), icon: Icon(icon, size: 20), label: Text(label)),
        );
    Widget secondary(String label, IconData icon, RequestStatus to) => Expanded(
          child: OutlinedButton.icon(onPressed: () => _press(to), icon: Icon(icon, size: 20), label: Text(label)),
        );
    return Row(children: switch (request.status) {
      RequestStatus.pending => [primary('확인 · 준비 시작', Icons.pan_tool_rounded, RequestStatus.inProgress)],
      RequestStatus.inProgress => [
          secondary('되돌리기', Icons.undo_rounded, RequestStatus.pending),
          const SizedBox(width: 10),
          primary('완료', Icons.check_rounded, RequestStatus.done),
        ],
      RequestStatus.done => [],
    });
  }

  /// 누르는 즉시 가벼운 진동 (서버 반영 성공 시 한 번 더: Alerts.success)
  void _press(RequestStatus to) {
    HapticFeedback.selectionClick();
    onStatus(to);
  }

  void _showDetails(BuildContext context) {
    final r = request;
    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 80, child: Text(label, style: const TextStyle(fontSize: 13, color: Colors.black54))),
            Expanded(child: Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
          ]),
        );
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(r.seat,
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: AppColors.navy)),
              const Spacer(),
              StatusBadge(status: r.status),
            ]),
            const SizedBox(height: 8),
            if (r.isMulti)
              row('요청 항목', r.lines.map((l) => l.meal == null ? l.text : '${l.text}\n   ↳ ${l.meal}').join('\n'))
            else ...[
              row('서비스', '${r.emoji} ${r.categoryLabel}'),
              row('요청 항목', r.item),
              row('수량', '${r.quantity}'),
              if (r.meal != null) row('선택 메뉴', r.meal!),
            ],
            if (r.passengerName?.isNotEmpty ?? false) row('탑승객', '🎫 ${r.passengerName} (고객 앱 티켓)'),
            row('추가 요청', r.note == null || r.note!.isEmpty ? '없음' : r.note!),
            row('요청 시각', '${_clock(r.createdAt)} (${_elapsed(now.difference(r.createdAt))})'),
            if (r.status == RequestStatus.done) row('완료 시각', _clock(r.updatedAt)),
            row('담당', r.handledBy ?? '없음'),
            if (r.status == RequestStatus.done) ...[
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                  label: const Text('다시 열기'),
                  onPressed: () async {
                    if (!await _confirmReopen(sheet)) return;
                    if (sheet.mounted) Navigator.of(sheet).pop();
                    onStatus(RequestStatus.inProgress);
                  },
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }

  Future<bool> _confirmReopen(BuildContext context) async {
    final r = request;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('요청을 다시 열까요?'),
        content: Text("${r.seat} · ${r.item} 요청이 다시 '준비 중'이 되고, 승객 화면에도 준비 중으로 표시됩니다."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('취소')),
          TextButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('다시 열기')),
        ],
      ),
    );
    return ok == true;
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

/// 🎫 탑승객 이름 (고객 앱 티켓 요청, UI_SPEC 4.1)
class TicketBadge extends StatelessWidget {
  const TicketBadge({super.key, required this.name});
  final String name;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: const Color(0xFFF6EEDC), borderRadius: BorderRadius.circular(20)),
        child: Text('🎫 $name',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xFF8A6116), fontSize: 12, fontWeight: FontWeight.w800)),
      );
}
