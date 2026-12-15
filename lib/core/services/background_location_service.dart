import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/api_endpoints.dart';
import '../utils/app_log.dart';
import 'api_service.dart';
import 'shared_preferences.dart';

/// Keeps sending the driver's location after the app is closed (swiped away),
/// while they are online or on a trip. While the app is open it stays quiet:
/// DriverHomeProvider does the sending.
///
/// Android runs a foreground service. iOS has none: the native side
/// (ClosedAppLocation in AppDelegate.swift) is woken when the phone moves.
abstract final class BackgroundLocationService {
  static bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get _isIOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static const _ios = MethodChannel('movezo/background_location');

  static Future<void> _invokeIOS(String method, [Object? arguments]) async {
    try {
      await _ios.invokeMethod<void>(method, arguments);
    } catch (error) {
      AppLog.error('Background location $method failed', error);
    }
  }

  static const _interval = Duration(seconds: 15);

  /// Call while the app is on screen: Android does not allow starting a
  /// location service from the background.
  static Future<void> start() async {
    if (_isIOS) {
      return _invokeIOS('start', {
        'driverUrl': ApiEndpoints.driverLocation,
        'tripUrl': ApiEndpoints.tripTrackingLocation('TRIP_ID'),
      });
    }
    if (!_supported) return;
    try {
      FlutterForegroundTask.init(
        androidNotificationOptions: AndroidNotificationOptions(
          channelId: 'movezo_background_location',
          channelName: 'Location when app is closed',
          channelImportance: NotificationChannelImportance.LOW,
          priority: NotificationPriority.LOW,
        ),
        iosNotificationOptions: const IOSNotificationOptions(),
        foregroundTaskOptions: ForegroundTaskOptions(
          eventAction: ForegroundTaskEventAction.repeat(
            _interval.inMilliseconds,
          ),
          allowWakeLock: true,
          allowWifiLock: true,
        ),
      );
      await _askBatteryExemption();
      if (await FlutterForegroundTask.isRunningService) return;
      await FlutterForegroundTask.startService(
        serviceId: 4101,
        serviceTypes: [ForegroundServiceTypes.location],
        notificationTitle: "You're online",
        notificationText: 'Movezo Partner keeps sharing your location.',
        callback: startBackgroundLocationTask,
      );
    } catch (error) {
      AppLog.error('Background location did not start', error);
    }
  }

  static const _alwaysAskedKey = 'ios_always_location_asked_at';

  /// iOS only: location access is "While Using", so the app cannot keep
  /// sharing the position once it is closed, and a trip's map freezes. True
  /// at most once a week, when the driver should be sent to Settings to pick
  /// "Always" (the system's own prompt appears only once).
  static Future<bool> shouldAskForAlways() async {
    if (!_isIOS) return false;
    try {
      if (await Geolocator.checkPermission() != LocationPermission.whileInUse) {
        return false;
      }
      return _dueThisWeek(_alwaysAskedKey);
    } catch (error) {
      return false;
    }
  }

  /// True when [key] was not stamped in the last 7 days; stamps it.
  static Future<bool> _dueThisWeek(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getInt(key);
    final now = DateTime.now();
    if (last != null &&
        now.difference(DateTime.fromMillisecondsSinceEpoch(last)) <
            const Duration(days: 7)) {
      return false;
    }
    await prefs.setInt(key, now.millisecondsSinceEpoch);
    return true;
  }

  static const _backgroundAskedKey = 'oem_background_asked_at';
  static const _backgroundOpenedKey = 'oem_background_opened';

  /// OnePlus, OPPO and Realme freeze the app a few minutes after the screen
  /// goes off (no location is sent, no request arrives) unless "Allow
  /// background activity" is on in the app's Battery usage page. Apps cannot
  /// read that switch, so this is true once a week until the driver opens
  /// the page.
  static Future<bool> shouldAskBackgroundActivity() async {
    if (!_supported) return false;
    try {
      final maker = await const MethodChannel(
        'movezo/device',
      ).invokeMethod<String>('manufacturer');
      if (!const {'oneplus', 'oppo', 'realme'}.contains(maker?.toLowerCase())) {
        return false;
      }
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_backgroundOpenedKey) ?? false) return false;
      return _dueThisWeek(_backgroundAskedKey);
    } catch (error) {
      return false;
    }
  }

  /// Opens App info, where Battery usage holds that switch.
  static Future<void> openBackgroundActivitySettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_backgroundOpenedKey, true);
    await openSettings();
  }

  /// Opens this app's page in Settings.
  static Future<void> openSettings() async {
    try {
      await Geolocator.openAppSettings();
    } catch (error) {
      AppLog.error('Settings not opened', error);
    }
  }

  static const _batteryAskedKey = 'battery_exemption_asked';

  /// Phones that stop background apps (OnePlus, Xiaomi…) kill the location
  /// service during a trip, so the customer's map freezes. Asks once to
  /// exempt the app from battery optimization.
  static Future<void> _askBatteryExemption() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_batteryAskedKey) ?? false) return;
      if (await FlutterForegroundTask.isIgnoringBatteryOptimizations) return;
      await prefs.setBool(_batteryAskedKey, true);
      await FlutterForegroundTask.requestIgnoreBatteryOptimization();
    } catch (error) {
      AppLog.error('Battery exemption not asked', error);
    }
  }

  static Future<void> stop() async {
    if (_isIOS) return _invokeIOS('stop');
    if (!_supported) return;
    try {
      if (await FlutterForegroundTask.isRunningService) {
        await FlutterForegroundTask.stopService();
      }
    } catch (error) {
      AppLog.error('Background location did not stop', error);
    }
  }
}

@pragma('vm:entry-point')
void startBackgroundLocationTask() =>
    FlutterForegroundTask.setTaskHandler(_LocationTask());

/// Runs apart from the app, so it reads everything from storage.
class _LocationTask extends TaskHandler {
  final _api = ApiService();
  bool _sending = false;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async =>
      WidgetsFlutterBinding.ensureInitialized();

  @override
  void onRepeatEvent(DateTime timestamp) => unawaited(_send());

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}

  Future<void> _send() async {
    if (_sending) return;
    _sending = true;
    try {
      final state = await AppPreferences.getBackgroundLocationState();
      // Logged out or offline: nothing more to share.
      if (!state.online || !state.signedIn) {
        await FlutterForegroundTask.stopService();
        return;
      }
      // The app is open and sending these itself.
      final now = DateTime.now();
      bool quiet(DateTime? last, Duration limit) =>
          last == null || now.difference(last) > limit;
      final sendDriver = quiet(
        state.lastDriverSend,
        const Duration(seconds: 75),
      );
      final tripId = state.tripId;
      final sendTrip =
          tripId != null &&
          quiet(state.lastTripSend, const Duration(seconds: 30));
      if (!sendDriver && !sendTrip) return;

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      final heading = position.heading >= 0 && position.heading < 360
          ? position.heading
          : 0.0;
      if (sendDriver) await _sendDriver(position, heading, state.vehicleId);
      if (sendTrip) await _sendTrip(tripId, position, heading);
    } on ApiException catch (error) {
      // The session ended: stop instead of retrying forever.
      if (error.statusCode == 401) await FlutterForegroundTask.stopService();
    } catch (error) {
      // No fix or no network: the next tick tries again.
      AppLog.error('Background location not sent', error);
    } finally {
      _sending = false;
    }
  }

  Future<void> _sendDriver(
    Position position,
    double heading,
    String? vehicleId,
  ) async {
    final response = await _api.postOptional(ApiEndpoints.driverLocation, {
      'lat': position.latitude,
      'lng': position.longitude,
      'heading': heading,
      'isOnline': true,
      if (vehicleId != null) 'vehicleId': int.tryParse(vehicleId) ?? vehicleId,
    });
    final data = response is Map ? response['data'] : null;
    // The server took the driver offline.
    if (data is Map && data['isOnline'] == false) {
      await AppPreferences.setDriverOnline(false);
      await AppPreferences.setOnlineVehicleId(null);
      await FlutterForegroundTask.stopService();
    }
  }

  Future<void> _sendTrip(
    String tripId,
    Position position,
    double heading,
  ) async {
    try {
      await _api.postOptional(ApiEndpoints.tripTrackingLocation(tripId), {
        'latitude': position.latitude,
        'longitude': position.longitude,
        'heading': heading,
        'speedKph': position.speed > 0
            ? double.parse((position.speed * 3.6).toStringAsFixed(1))
            : 0,
        if (position.accuracy > 0)
          'accuracyMeters': double.parse(position.accuracy.toStringAsFixed(1)),
      });
    } on ApiException catch (error) {
      // The trip finished or was cancelled while the app was closed.
      if (!const {404, 409, 410}.contains(error.statusCode)) rethrow;
      await AppPreferences.setTrackedTripId(null);
    }
  }
}
