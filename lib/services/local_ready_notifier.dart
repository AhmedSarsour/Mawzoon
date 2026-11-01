import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/localization/localized_text.dart';
import '../features/order_tracking/domain/ready_notice.dart';
import '../features/order_tracking/domain/tracked_order.dart';

/// [ReadyNotifier] on local notifications. The plugin is a singleton already
/// initialised at launch by the reflection notifier. Failures are swallowed: a
/// missed notification must never disturb the order screen.
final class LocalReadyNotifier implements ReadyNotifier {
  /// Creates the notifier.
  LocalReadyNotifier({
    FlutterLocalNotificationsPlugin? plugin,
    Future<SharedPreferences> Function()? preferences,
  })  : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
        _preferences = preferences ?? SharedPreferences.getInstance;

  final FlutterLocalNotificationsPlugin _plugin;
  final Future<SharedPreferences> Function() _preferences;

  /// The storage key.
  static const String key = 'mawzoon.ready_notice.v1';
  static const int _slot = 2001;
  static const String _channel = 'order_status';

  @override
  Future<ReadyChoice> choice() async {
    final String? stored = (await _preferences()).getString(key);
    return ReadyChoice.values.firstWhere(
      (ReadyChoice c) => c.name == stored,
      orElse: () => ReadyChoice.unasked,
    );
  }

  @override
  Future<void> accept() async {
    await (await _preferences()).setString(key, ReadyChoice.on.name);
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      await _plugin
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, sound: true);
    } catch (error) {
      debugPrint('notification permission failed: $error');
    }
  }

  @override
  Future<void> decline() async =>
      (await _preferences()).setString(key, ReadyChoice.off.name);

  @override
  Future<void> update(TrackedOrder order, AppLanguage language) async {
    try {
      if (await choice() != ReadyChoice.on) return;
      final OrderNotice? notice = noticeFor(
        order,
        language,
        android: defaultTargetPlatform == TargetPlatform.android,
      );
      if (notice == null) {
        await _plugin.cancel(id: _slot);
        return;
      }
      await _plugin.show(
        id: _slot,
        title: language == AppLanguage.arabic ? 'موزون' : 'Mawzoon',
        body: notice.body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channel,
            language == AppLanguage.arabic ? 'حالة الطلب' : 'Order status',
            importance: notice.ongoing ? Importance.low : Importance.high,
            priority: notice.ongoing ? Priority.low : Priority.high,
            ongoing: notice.ongoing,
            playSound: !notice.ongoing,
            enableVibration: !notice.ongoing,
          ),
          iOS: const DarwinNotificationDetails(),
        ),
      );
    } catch (error) {
      debugPrint('order notice failed: $error');
    }
  }
}
