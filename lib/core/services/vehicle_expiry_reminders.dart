import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../screens/vehicle/vehicle_expiry.dart';

/// Reminders 30 / 7 / 1 days before each vehicle document expires, as local
/// notifications at 9 AM. Rescheduled whenever the vehicles load, so a
/// renewed document drops its old reminders.
class VehicleExpiryReminders {
  VehicleExpiryReminders._();

  static const _payload = 'vehicle_expiry';
  static const _channel = AndroidNotificationChannel(
    'movezo_updates',
    'Job updates',
    description: 'Job, payout and offer updates from Movezo',
    importance: Importance.high,
  );
  static bool _timeZonesReady = false;

  /// The reminders for [vehicles]: (id, when, title, body), only those
  /// still in the future.
  @visibleForTesting
  static List<(int, DateTime, String, String)> plan(
    List<Map<String, dynamic>> vehicles, {
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final reminders = <(int, DateTime, String, String)>[];
    for (final vehicle in vehicles) {
      final number = vehicle['registrationNumber']?.toString() ?? '';
      final id = vehicle['id']?.toString() ?? number;
      for (final document in VehicleDocument.values) {
        final expiresOn = VehicleExpiry.expiryOf(vehicle, document);
        if (expiresOn == null) continue;
        for (final days in VehicleExpiry.reminderDays) {
          final day = expiresOn.subtract(Duration(days: days));
          final at = DateTime(day.year, day.month, day.day, 9);
          if (!at.isAfter(current)) continue;
          final name = document.labelKey.tr();
          reminders.add((
            // Stable per vehicle, document and day; within 31 bits.
            Object.hash(id, document.name, days) & 0x3fffffff,
            at,
            days == 1
                ? 'vehicle_reminder_title_tomorrow'.tr(args: [name])
                : 'vehicle_reminder_title'.tr(args: [name, '$days']),
            'vehicle_reminder_body'.tr(args: [name, number]),
          ));
        }
      }
    }
    return reminders;
  }

  /// Replaces the scheduled vehicle reminders with those for [vehicles].
  static Future<void> schedule(List<Map<String, dynamic>> vehicles) async {
    if (kIsWeb) return;
    try {
      if (!_timeZonesReady) {
        tz_data.initializeTimeZones();
        _timeZonesReady = true;
      }
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(_channel);
      for (final pending in await plugin.pendingNotificationRequests()) {
        if (pending.payload == _payload) await plugin.cancel(id: pending.id);
      }
      for (final (id, at, title, body) in plan(vehicles)) {
        await plugin.zonedSchedule(
          id: id,
          // An absolute instant, so no device time zone name is needed.
          scheduledDate: tz.TZDateTime.from(at.toUtc(), tz.UTC),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: title,
          body: body,
          payload: _payload,
          notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(
              _channel.id,
              _channel.name,
              channelDescription: _channel.description,
              importance: Importance.high,
              icon: 'ic_stat_movezo',
            ),
            iOS: const DarwinNotificationDetails(),
          ),
        );
      }
    } catch (error) {
      // Reminders are a convenience; the vehicle list still shows expiry.
      debugPrint('[Vehicle reminders] not scheduled: $error');
    }
  }
}
