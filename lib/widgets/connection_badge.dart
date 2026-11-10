import 'package:flutter/material.dart';

import '../state/request_store.dart';

class ConnectionBadge extends StatelessWidget {
  const ConnectionBadge({super.key, required this.connection, this.onDark = true});

  final Connection connection;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final (color, text) = switch (connection) {
      Connection.live => (Colors.greenAccent.shade700, '실시간'),
      Connection.connecting => (Colors.amber, '연결 중'),
      Connection.offline => (Colors.redAccent, '연결 끊김'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: onDark ? Colors.white.withValues(alpha: 0.15) : Colors.black.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(text,
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, color: onDark ? Colors.white : Colors.black87)),
      ]),
    );
  }
}
