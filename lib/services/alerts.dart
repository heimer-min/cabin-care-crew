import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../models/cabin_request.dart';

/// 새 요청 알림: 진동 + 알림음 + 상단 배너 (iOS·Android 공통)
class Alerts {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static int _nextId = 1;

  static const _androidChannel = AndroidNotificationDetails(
    'new_requests',
    '새 요청',
    channelDescription: '승객의 새 서비스 요청 알림',
    importance: Importance.high,
    priority: Priority.high,
  );

  static Future<void> init() async {
    if (kIsWeb) return;
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        // 앱이 화면에 떠 있을 때도 배너가 보이도록
        defaultPresentBanner: true,
        defaultPresentList: true,
        defaultPresentSound: true,
      ),
    );
    await _plugin.initialize(settings: settings);
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    _ready = true;
  }

  static Future<void> newRequest(CabinRequest r, {required bool sound}) async {
    HapticFeedback.heavyImpact();
    if (!_ready) return;
    final lines = [
      r.item + (r.quantity > 1 ? ' ×${r.quantity}' : ''),
      if (r.meal != null) '🍽️ ${r.meal}',
      if (r.note != null && r.note!.isNotEmpty) '💬 ${r.note}',
    ];
    await _plugin.show(
      id: _nextId++,
      title: '${r.seat} · ${r.categoryLabel}',
      body: lines.join('\n'),
      notificationDetails: NotificationDetails(
        android: _androidChannel,
        iOS: DarwinNotificationDetails(presentSound: sound, threadIdentifier: 'requests'),
      ),
    );
  }

  static void success() => HapticFeedback.mediumImpact();
}
