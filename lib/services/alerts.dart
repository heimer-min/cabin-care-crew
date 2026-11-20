import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'package:cabin_core/cabin_core.dart';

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
    icon: 'ic_stat_crew', // 상태바용 흰색 ✦ (res/drawable-*/ic_stat_crew.png)
    color: Color(0xFFC9AA73), // AppColors.gold — 알림 아이콘 강조색
  );

  static Future<void> init() async {
    if (kIsWeb) return;
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('ic_stat_crew'),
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
      r.isMulti ? r.itemsText : r.item + (r.quantity > 1 ? ' ×${r.quantity}' : ''),
      if (r.meal != null) '🍽️ ${r.meal}',
      if (r.note != null && r.note!.isNotEmpty) '💬 ${r.note}',
    ];
    await _plugin.show(
      id: _nextId++,
      title: '${r.seat} · ${r.isMulti ? r.title : r.categoryLabel}',
      body: lines.join('\n'),
      notificationDetails: NotificationDetails(
        android: _androidChannel,
        iOS: DarwinNotificationDetails(presentSound: sound, threadIdentifier: 'requests'),
      ),
    );
  }

  /// 접수된 채 오래 기다리는 요청 다시 알림 (5분·10분)
  static Future<void> reminder(CabinRequest r, int minutes, {required bool sound}) async {
    HapticFeedback.heavyImpact();
    if (!_ready) return;
    await _plugin.show(
      id: _nextId++,
      title: '⏰ ${r.seat} 요청 $minutes분째 대기 중',
      body: r.isMulti ? r.itemsText : r.title,
      notificationDetails: NotificationDetails(
        android: _androidChannel,
        iOS: DarwinNotificationDetails(presentSound: sound, threadIdentifier: 'requests'),
      ),
    );
  }

  /// (시연 브랜치) 부사무장 이코노미 지원: 일반석 요청이 접수된 채 오래 기다림 (UI_SPEC 7.3)
  static Future<void> backup(CabinRequest r, int minutes, {required bool sound}) async {
    HapticFeedback.heavyImpact();
    if (!_ready) return;
    await _plugin.show(
      id: _nextId++,
      title: '🆘 ${r.seat} 요청 $minutes분째 대기 — 지원',
      body: r.isMulti ? r.itemsText : r.title,
      notificationDetails: NotificationDetails(
        android: _androidChannel,
        iOS: DarwinNotificationDetails(presentSound: sound, threadIdentifier: 'requests'),
      ),
    );
  }

  static void success() => HapticFeedback.mediumImpact();
}
