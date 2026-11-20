import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n.dart';
import '../services/passenger_repository.dart';
import '../services/qr_nav.dart';
import 'service_screen.dart';

/// (시연 브랜치) HTML 티켓 화면의 [기내 서비스 요청] → 여기 (`app/?tail=…&seat=…&go=service`). UI_SPEC 7.5
/// 탑승권(운항편·좌석)을 불러와 바로 요청 화면을 열고, 보내거나 뒤로 가면 HTML 티켓 화면으로 돌아간다.
/// 보냈으면 'qrSent'(보낸 시각)를 남겨 티켓 화면이 '요청이 전달되었습니다'를 띄우게 한다.
class QrServiceEntry extends StatefulWidget {
  const QrServiceEntry({super.key, required this.repo});
  final PassengerRepository repo;

  @override
  State<QrServiceEntry> createState() => _QrServiceEntryState();
}

class _QrServiceEntryState extends State<QrServiceEntry> {
  bool _failed = false;

  String get _ticketUrl {
    final q = widget.repo.qr!;
    return '../?tail=${Uri.encodeComponent(q.tail)}&seat=${Uri.encodeComponent(q.seat)}';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  Future<void> _open() async {
    try {
      final b = await widget.repo.qrBooking();
      if (!mounted) return;
      // 미끄러지는 전환 없이 바로 (티켓 화면에서 넘어온 것처럼)
      final sent = await Navigator.of(context).push<bool>(
        PageRouteBuilder(
          pageBuilder: (_, _, _) => ServiceScreen(repo: widget.repo, booking: b),
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
        ),
      );
      if (sent == true) {
        await (await SharedPreferences.getInstance()).setInt('qrSent', DateTime.now().millisecondsSinceEpoch);
      }
      backToTicket(_ticketUrl);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF2F4F7),
        body: Center(
          child: _failed
              ? Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(L.t('loadFail')),
                  TextButton(onPressed: () => backToTicket(_ticketUrl), child: Text(L.t('close'))),
                ])
              : const CircularProgressIndicator(),
        ),
      );
}
