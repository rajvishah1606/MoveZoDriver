import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../screens/orders/models/driver_order.dart';
import '../../screens/trip_module/models/trip_offer_data.dart';

/// DA-20: local notifications before an accepted scheduled pickup:
/// at T-30 min "Time to head out for your 10:00 AM trip 🚚", and at T-10 min
/// "Head out now or your job may be reassigned" unless navigation to the
/// pickup has started. Rescheduled whenever the upcoming jobs load.
class ScheduledJobReminders {
  ScheduledJobReminders._();

  static const payloadPrefix = 'scheduled_job:';

  /// A time the driver chose; kept apart so a reschedule leaves it alone.
  static const customPrefix = 'scheduled_custom:';
  static const headOutMinutes = 30;
  static const lastCallMinutes = 10;
  static const _startedKey = 'scheduled_job_navigation_started';

  static const _channel = AndroidNotificationChannel(
    'movezo_updates',
    'Job updates',
    description: 'Job, payout and offer updates from Movezo',
    importance: Importance.high,
  );
  static bool _timeZonesReady = false;

  /// Notification id for a trip's reminder (stable, within 31 bits).
  static int idFor(String tripId, int minutesBefore) =>
      Object.hash('scheduled_job', tripId, minutesBefore) & 0x3fffffff;

  /// The trip of a tapped reminder, waiting for Home to open directions.
  static final ValueNotifier<String?> tapped = ValueNotifier(null);

  /// Takes a tapped notification's [payload]; false when it is not one of
  /// these reminders.
  static bool handleTap(String payload) {
    for (final prefix in const [payloadPrefix, customPrefix]) {
      if (!payload.startsWith(prefix)) continue;
      tapped.value = payload.substring(prefix.length);
      return true;
    }
    return false;
  }

  /// "Vastrapur Lake Road", for the reminder text.
  static String _pickupName(TripOfferData offer) {
    final name = offer.pickupAddress.split(',').first.trim();
    return name.isEmpty || name == '—' ? 'scheduled_pickup_unknown'.tr() : name;
  }

  /// A chosen reminder must be after now and before the pickup (FV-219).
  static bool isValidCustomTime(
    DateTime at,
    DateTime pickup, {
    DateTime? now,
  }) => at.isAfter(now ?? DateTime.now()) && at.isBefore(pickup);

  static Future<void> _prepare(FlutterLocalNotificationsPlugin plugin) async {
    if (!_timeZonesReady) {
      tz_data.initializeTimeZones();
      _timeZonesReady = true;
    }
    await plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(_channel);
  }

  static Future<void> _add(
    FlutterLocalNotificationsPlugin plugin,
    int id,
    DateTime at,
    String title,
    String body,
    String payload,
  ) => plugin.zonedSchedule(
    id: id,
    scheduledDate: tz.TZDateTime.from(at.toUtc(), tz.UTC),
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    title: title,
    body: body,
    payload: payload,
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

  /// The driver's own reminder at [at] for the [pickup] of [tripId],
  /// replacing an earlier one. False when it could not be set.
  static Future<bool> scheduleCustom(
    String tripId,
    DateTime at,
    DateTime pickup, {
    String? pickupName,
  }) async {
    if (kIsWeb || tripId.isEmpty || !isValidCustomTime(at, pickup)) {
      return false;
    }
    try {
      final plugin = FlutterLocalNotificationsPlugin();
      await _prepare(plugin);
      final time = TripOfferData.clockLabel(pickup);
      await _add(
        plugin,
        idFor(tripId, 0),
        at,
        'scheduled_custom_title'.tr(args: [time]),
        'scheduled_reminder_body'.tr(
          args: [pickupName ?? 'scheduled_pickup_unknown'.tr()],
        ),
        '$customPrefix$tripId',
      );
      return true;
    } catch (error) {
      debugPrint('[Scheduled job reminders] custom not scheduled: $error');
      return false;
    }
  }

  /// The reminders for [upcoming] jobs: (id, when, title, body, payload),
  /// only those still ahead. [started]: trips whose navigation to pickup
  /// has begun (no T-10 warning).
  @visibleForTesting
  static List<(int, DateTime, String, String, String)> plan(
    List<Map<String, dynamic>> upcoming, {
    Set<String> started = const {},
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final reminders = <(int, DateTime, String, String, String)>[];
    for (final data in upcoming) {
      final tripId = DriverOrder.fromJson(data).tripId;
      final offer = TripOfferData(data);
      final at = offer.scheduledAt;
      if (tripId.isEmpty || at == null) continue;
      final time = TripOfferData.clockLabel(at);
      final headOut = at.subtract(const Duration(minutes: headOutMinutes));
      if (headOut.isAfter(current)) {
        reminders.add((
          idFor(tripId, headOutMinutes),
          headOut,
          'scheduled_reminder_title'.tr(args: [time]),
          'scheduled_reminder_body'.tr(args: [_pickupName(offer)]),
          '$payloadPrefix$tripId',
        ));
      }
      final lastCall = at.subtract(const Duration(minutes: lastCallMinutes));
      if (!started.contains(tripId) && lastCall.isAfter(current)) {
        reminders.add((
          idFor(tripId, lastCallMinutes),
          lastCall,
          'scheduled_last_call_title'.tr(),
          'scheduled_last_call_body'.tr(args: [time, _pickupName(offer)]),
          '$payloadPrefix$tripId',
        ));
      }
    }
    return reminders;
  }

  /// Trips whose navigation to the pickup has begun on this phone.
  static Future<Set<String>> startedTrips() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_startedKey) ?? const []).toSet();
  }

  /// Replaces the scheduled-job reminders with those for [upcoming].
  static Future<void> schedule(List<Map<String, dynamic>> upcoming) async {
    if (kIsWeb) return;
    try {
      final started = await startedTrips();
      final plugin = FlutterLocalNotificationsPlugin();
      await _prepare(plugin);
      final trips = {
        for (final data in upcoming) DriverOrder.fromJson(data).tripId,
      };
      for (final pending in await plugin.pendingNotificationRequests()) {
        final payload = pending.payload ?? '';
        // A chosen reminder goes only with its job.
        if (payload.startsWith(payloadPrefix) ||
            (payload.startsWith(customPrefix) &&
                !trips.contains(payload.substring(customPrefix.length)))) {
          await plugin.cancel(id: pending.id);
        }
      }
      for (final (id, at, title, body, payload) in plan(
        upcoming,
        started: started,
      )) {
        await _add(plugin, id, at, title, body, payload);
      }
    } catch (error) {
      // A convenience; the Home card still counts down.
      debugPrint('[Scheduled job reminders] not scheduled: $error');
    }
  }

  /// Navigation to the pickup started: drop the T-10 warning.
  static Future<void> navigationStarted(String tripId) async {
    if (tripId.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final started = (prefs.getStringList(_startedKey) ?? const []).toSet()
        ..add(tripId);
      await prefs.setStringList(_startedKey, started.toList());
      if (kIsWeb) return;
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.cancel(id: idFor(tripId, lastCallMinutes));
      await plugin.cancel(id: idFor(tripId, 0));
    } catch (error) {
      debugPrint('[Scheduled job reminders] not cancelled: $error');
    }
  }
}
