import 'package:cabin_core/cabin_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n.dart';

/// 결항 알림 (v4.7, UI_SPEC 4.6.3)
/// - 앱이 켜져 있거나 뒤에 있을 때: 실시간(운항편 변경)으로 결항을 받으면 휴대폰 알림 + 앱 안 안내창
/// - 앱을 완전히 닫아 둔 동안의 결항은 다음에 열 때 안내창으로 (꺼진 앱에 보내는 진짜 푸시는 FCM이 필요 — SPEC 10장)
/// 같은 티켓의 결항은 한 번만 알린다 (기기에 알린 예약 id 저장)
class Notices {
  Notices._();
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static const _seenKey = 'cabin-care-cancel-noticed';

  static const _android = AndroidNotificationDetails(
    'flight_changes',
    '항공편 변경',
    channelDescription: '예약한 항공편의 결항 안내',
    importance: Importance.high,
    priority: Priority.high,
    icon: 'ic_stat_notice',
    color: Color(0xFFC62828),
  );

  static Future<void> init() async {
    if (kIsWeb || _ready) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_notice'),
          iOS: DarwinInitializationSettings(defaultPresentBanner: true, defaultPresentList: true, defaultPresentSound: true),
        ),
      );
      await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
      await _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(alert: true, sound: true);
      _ready = true;
    } catch (_) {
      // 알림을 못 써도 앱 안 안내창은 그대로
    }
  }

  /// 아직 알리지 않은 결항 티켓 (지난 날짜 제외). [seen]에 없는 것만
  static Future<List<Booking>> unseenCancellations(List<Booking> list, bool Function(Booking) upcoming) async {
    final p = await SharedPreferences.getInstance();
    final seen = (p.getStringList(_seenKey) ?? const <String>[]).toSet();
    return list.where((b) => !b.cancelled && b.flight?.cancelled == true && upcoming(b) && !seen.contains(_tag(b))).toList();
  }

  static Future<void> markSeen(Iterable<Booking> list) async {
    final p = await SharedPreferences.getInstance();
    final seen = (p.getStringList(_seenKey) ?? const <String>[]).toSet()..addAll(list.map(_tag));
    await p.setStringList(_seenKey, seen.toList());
  }

  /// 예약 id + 운항편: 결항 뒤 다른 편으로 바꿨다가 그 편도 결항되면 다시 알림
  static String _tag(Booking b) => '${b.id}|${b.flightUid}';

  static String title(Booking b) => L.t('cancelAlertTitle', {'flight': b.flight?.flightNo ?? b.flightUid});
  static String body(Booking b) {
    final f = b.flight!;
    return L.t('cancelAlertBody', {'date': L.date(f.flightDate), 'route': '${f.origin} → ${f.destination}'});
  }

  /// 휴대폰 알림 (앱이 뒤에 있을 때 바로 보이게)
  static Future<void> show(Booking b) async {
    if (!_ready) return;
    await _plugin.show(
      id: b.id.hashCode & 0x7fffffff,
      title: title(b),
      body: body(b),
      notificationDetails: const NotificationDetails(android: _android, iOS: DarwinNotificationDetails(threadIdentifier: 'flight-changes')),
    );
  }
}
