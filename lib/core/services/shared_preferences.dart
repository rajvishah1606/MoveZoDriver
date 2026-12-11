import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class AppPreferences {
  AppPreferences._();

  // ---------------------------------------------------------------------------
  // Keys
  // ---------------------------------------------------------------------------

  static const String onboardingKey = "onboarding_seen";
  static const String languageSelectedKey = "language_selected";
  static const String languageCodeKey = "language_code";

  static const String accessTokenKey = "access_token";
  static const String refreshTokenKey = "refresh_token";

  static const String userKey = "user_data";
  static const String driverOnlineKey = "driver_is_online";
  static const String onlineVehicleKey = "driver_online_vehicle_id";
  static const String stopAfterJobKey = "driver_stop_after_job";
  static const String driverSuspendedUntilKey = "driver_suspended_until";
  static const String awaitingVehicleKey = "driver_awaiting_vehicle";
  static const String capacityShareKey = "capacity_share";
  static const String driverSettingsKey = "driver_settings";
  static const String tripProgressKey = "trip_progress";
  static const String nextTripKey = "next_trip_id";
  static const String tripDeliveryOtpKey = "trip_delivery_otp";
  static const String tripOtpAttemptsKey = "trip_otp_attempts_left";
  static const String tripPickupArrivedKey = "trip_pickup_arrived_at";
  static const String tripDetentionKey = "trip_detention";
  static const String installationIdKey = "firebase_installation_id";
  static const String requestAlertKey = "last_request_alert";
  static const String eventAlertsKey = "recent_event_alerts";

  /// Reads the stored values again: for a background isolate, whose copy
  /// doesn't follow the app's changes.
  static Future<void> reload() async =>
      (await SharedPreferences.getInstance()).reload();

  // ---------------------------------------------------------------------------
  // Onboarding
  // ---------------------------------------------------------------------------

  static Future<bool> isOnboardingSeen() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(onboardingKey) ?? false;
  }

  static Future<void> setOnboardingSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(onboardingKey, true);
  }

  // ---------------------------------------------------------------------------
  // Language
  // ---------------------------------------------------------------------------

  static Future<bool> isLanguageSelected() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(languageSelectedKey) ?? false;
  }

  static Future<void> setLanguageSelected() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(languageSelectedKey, true);
  }

  static Future<void> setLanguageCode(String languageCode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(languageCodeKey, languageCode);
    await prefs.setBool(languageSelectedKey, true);
  }

  static Future<String?> getLanguageCode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(languageCodeKey);
  }

  // ---------------------------------------------------------------------------
  // Access Token
  // ---------------------------------------------------------------------------

  static Future<void> setAccessToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(accessTokenKey, token);
  }

  static Future<String?> getAccessToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(accessTokenKey);
  }

  // ---------------------------------------------------------------------------
  // Refresh Token
  // ---------------------------------------------------------------------------

  static Future<void> setRefreshToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(refreshTokenKey, token);
  }

  static Future<String?> getRefreshToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(refreshTokenKey);
  }

  // ---------------------------------------------------------------------------
  // User
  // ---------------------------------------------------------------------------

  static Future<void> saveUser(Map<String, dynamic> user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(userKey, jsonEncode(user));
  }

  static Future<Map<String, dynamic>?> getUser() async {
    final prefs = await SharedPreferences.getInstance();

    final data = prefs.getString(userKey);

    if (data == null) return null;

    return jsonDecode(data);
  }

  // ---------------------------------------------------------------------------
  // Driver availability
  // ---------------------------------------------------------------------------

  static const _trackedTripKey = 'tracked_trip_id';
  static const _driverSendKey = 'location_sent_at';
  static const _tripSendKey = 'trip_location_sent_at';

  /// The trip whose live location is being shared; null when there is none.
  static Future<void> setTrackedTripId(String? id) async {
    final prefs = await SharedPreferences.getInstance();
    id == null
        ? await prefs.remove(_trackedTripKey)
        : await prefs.setString(_trackedTripKey, id);
  }

  /// When the open app last sent a location (see BackgroundLocationService).
  static Future<void> markLocationSent({bool trip = false}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      trip ? _tripSendKey : _driverSendKey,
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// Read fresh from disk: it is used outside the app's own isolate.
  static Future<
    ({
      bool online,
      bool signedIn,
      String? vehicleId,
      String? tripId,
      DateTime? lastDriverSend,
      DateTime? lastTripSend,
    })
  >
  getBackgroundLocationState() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    DateTime? time(String key) {
      final value = prefs.getInt(key);
      return value == null ? null : DateTime.fromMillisecondsSinceEpoch(value);
    }

    return (
      online: prefs.getBool(driverOnlineKey) ?? false,
      signedIn: (prefs.getString(accessTokenKey) ?? '').isNotEmpty,
      vehicleId: prefs.getString(onlineVehicleKey),
      tripId: prefs.getString(_trackedTripKey),
      lastDriverSend: time(_driverSendKey),
      lastTripSend: time(_tripSendKey),
    );
  }

  /// The vehicle the driver last went online with.
  static Future<void> setOnlineVehicleId(String? id) async {
    final prefs = await SharedPreferences.getInstance();
    id == null
        ? await prefs.remove(onlineVehicleKey)
        : await prefs.setString(onlineVehicleKey, id);
  }

  static Future<String?> getOnlineVehicleId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(onlineVehicleKey);
  }

  static Future<void> setDriverOnline(bool isOnline) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(driverOnlineKey, isOnline);
  }

  /// Records that [loadId] is being alerted. False when it already was in
  /// the last [window], by the socket or the push (they run apart, so this
  /// is read fresh from disk).
  static Future<bool> claimRequestAlert(
    String loadId, {
    DateTime? now,
    Duration window = const Duration(seconds: 60),
  }) async {
    if (loadId.isEmpty) return true;
    final preferences = await SharedPreferences.getInstance();
    await preferences.reload();
    final at = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final last = preferences.getString(requestAlertKey)?.split('|');
    if (last != null &&
        last.length == 2 &&
        last.first == loadId &&
        at - (int.tryParse(last.last) ?? 0) < window.inMilliseconds) {
      return false;
    }
    await preferences.setString(requestAlertKey, '$loadId|$at');
    return true;
  }

  /// Like [claimRequestAlert], for the other events: false when [key] was
  /// announced in the last [window], by the socket or the push.
  static Future<bool> claimEventAlert(
    String key, {
    DateTime? now,
    Duration window = const Duration(seconds: 60),
  }) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.reload();
    final at = (now ?? DateTime.now()).millisecondsSinceEpoch;
    // "time key" entries, the old ones dropped.
    final recent = [
      for (final entry
          in preferences.getStringList(eventAlertsKey) ?? const <String>[])
        if (at - (int.tryParse(entry.split(' ').first) ?? 0) <
            window.inMilliseconds)
          entry,
    ];
    if (recent.any((entry) => entry.substring(entry.indexOf(' ') + 1) == key)) {
      return false;
    }
    await preferences.setStringList(eventAlertsKey, [...recent, '$at $key']);
    return true;
  }

  /// The driver asked for no new requests after the current job.
  static Future<bool> getStopAfterJob() async =>
      (await SharedPreferences.getInstance()).getBool(stopAfterJobKey) ?? false;

  static Future<void> setStopAfterJob(bool value) async {
    final preferences = await SharedPreferences.getInstance();
    value
        ? await preferences.setBool(stopAfterJobKey, true)
        : await preferences.remove(stopAfterJobKey);
  }

  /// No vehicle is verified yet, so requests aren't notified.
  static Future<bool> getAwaitingVehicle() async =>
      (await SharedPreferences.getInstance()).getBool(awaitingVehicleKey) ??
      false;

  static Future<void> setAwaitingVehicle(bool value) async {
    final preferences = await SharedPreferences.getInstance();
    value
        ? await preferences.setBool(awaitingVehicleKey, true)
        : await preferences.remove(awaitingVehicleKey);
  }

  static Future<bool?> getDriverOnline() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(driverOnlineKey);
  }

  /// End of the suspension after the driver cancelled an accepted trip;
  /// `null` clears it.
  static Future<void> setDriverSuspendedUntil(DateTime? until) async {
    final prefs = await SharedPreferences.getInstance();
    if (until == null) {
      await prefs.remove(driverSuspendedUntilKey);
    } else {
      await prefs.setString(
        driverSuspendedUntilKey,
        until.toUtc().toIso8601String(),
      );
    }
  }

  static Future<DateTime?> getDriverSuspendedUntil() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(driverSuspendedUntilKey);
    return value == null ? null : DateTime.tryParse(value)?.toLocal();
  }

  /// Capacity Share (Saver) on the home screen: on/off, free weight and
  /// free space. Kept on the phone; there is no API for it yet.
  static Future<void> setCapacityShare(Map<String, dynamic> value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(capacityShareKey, jsonEncode(value));
  }

  /// Settings screen choices (see DriverSettings).
  static Future<void> setDriverSettings(Map<String, dynamic> value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(driverSettingsKey, jsonEncode(value));
  }

  static Future<Map<String, dynamic>?> getDriverSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(driverSettingsKey);
    if (raw == null) return null;
    try {
      final value = jsonDecode(raw);
      return value is Map ? Map<String, dynamic>.from(value) : null;
    } on FormatException {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> getCapacityShare() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(capacityShareKey);
    if (raw == null) return null;
    try {
      final value = jsonDecode(raw);
      return value is Map ? Map<String, dynamic>.from(value) : null;
    } on FormatException {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Push notification installation
  // ---------------------------------------------------------------------------

  /// Returns an app-installation identifier that survives sign-out and app
  /// restarts. This is intentionally not a hardware identifier.
  static Future<String> getOrCreateInstallationId() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(installationIdKey)?.trim() ?? '';
    if (stored.isNotEmpty) return stored;

    const uuid = Uuid();
    final generated = uuid.v4();
    await prefs.setString(installationIdKey, generated);
    return generated;
  }

  // ---------------------------------------------------------------------------
  // Trip progress
  // ---------------------------------------------------------------------------

  /// Stores the last completed transition for each trip so an active trip can
  /// resume at the next screen after the application is restarted.
  static Future<void> setTripProgress(String tripId, String stage) async {
    final id = tripId.trim();
    if (id.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final progress = _tripProgressMap(prefs.getString(tripProgressKey));
    progress[id] = stage;
    await prefs.setString(tripProgressKey, jsonEncode(progress));
  }

  static Future<String?> getTripProgress(String tripId) async {
    final id = tripId.trim();
    if (id.isEmpty) return null;

    final prefs = await SharedPreferences.getInstance();
    return _tripProgressMap(prefs.getString(tripProgressKey))[id];
  }

  static Future<void> removeTripProgress(String tripId) async {
    final id = tripId.trim();
    if (id.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final progress = _tripProgressMap(prefs.getString(tripProgressKey));
    if (progress.remove(id) == null) return;
    await prefs.setString(tripProgressKey, jsonEncode(progress));
  }

  /// The trip accepted while another was in progress: it starts after the
  /// current one is delivered and its payment received.
  static Future<String?> getNextTripId() async =>
      (await SharedPreferences.getInstance()).getString(nextTripKey);

  static Future<void> setNextTripId(String? tripId) async {
    final prefs = await SharedPreferences.getInstance();
    final id = tripId?.trim() ?? '';
    if (id.isEmpty) {
      await prefs.remove(nextTripKey);
    } else {
      await prefs.setString(nextTripKey, id);
    }
  }

  static Future<void> setTripDeliveryOtp(String tripId, String otp) async {
    final id = tripId.trim();
    final value = otp.trim();
    if (id.isEmpty || value.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final otpByTrip = _tripProgressMap(prefs.getString(tripDeliveryOtpKey));
    otpByTrip[id] = value;
    await prefs.setString(tripDeliveryOtpKey, jsonEncode(otpByTrip));
  }

  static Future<String?> getTripDeliveryOtp(String tripId) async {
    final id = tripId.trim();
    if (id.isEmpty) return null;

    final prefs = await SharedPreferences.getInstance();
    return _tripProgressMap(prefs.getString(tripDeliveryOtpKey))[id];
  }

  static Future<void> removeTripDeliveryOtp(String tripId) async {
    final id = tripId.trim();
    if (id.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final otpByTrip = _tripProgressMap(prefs.getString(tripDeliveryOtpKey));
    if (otpByTrip.remove(id) == null) return;
    await prefs.setString(tripDeliveryOtpKey, jsonEncode(otpByTrip));
  }

  /// OTP attempts left, kept on disk so closing or restarting the app does
  /// not hand out fresh attempts. [kind]: 'pickup' or 'delivery'.
  static Future<void> setTripOtpAttempts(
    String tripId,
    String kind,
    int? left,
  ) async {
    final id = tripId.trim();
    if (id.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final byKey = _tripProgressMap(prefs.getString(tripOtpAttemptsKey));
    if (left == null) {
      if (byKey.remove('$kind:$id') == null) return;
    } else {
      byKey['$kind:$id'] = '$left';
    }
    await prefs.setString(tripOtpAttemptsKey, jsonEncode(byKey));
  }

  static Future<int?> getTripOtpAttempts(String tripId, String kind) async {
    final prefs = await SharedPreferences.getInstance();
    final value = _tripProgressMap(
      prefs.getString(tripOtpAttemptsKey),
    )['$kind:${tripId.trim()}'];
    return int.tryParse(value ?? '');
  }

  /// When the driver marked arrival at the trip's pickup (waiting time).
  static Future<void> setTripPickupArrivedAt(String tripId, DateTime at) async {
    final id = tripId.trim();
    if (id.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final byTrip = _tripProgressMap(prefs.getString(tripPickupArrivedKey));
    byTrip[id] = at.toUtc().toIso8601String();
    await prefs.setString(tripPickupArrivedKey, jsonEncode(byTrip));
  }

  static Future<DateTime?> getTripPickupArrivedAt(String tripId) async {
    final id = tripId.trim();
    if (id.isEmpty) return null;
    final prefs = await SharedPreferences.getInstance();
    final value = _tripProgressMap(prefs.getString(tripPickupArrivedKey))[id];
    return DateTime.tryParse(value ?? '')?.toLocal();
  }

  /// When the driver marked arrival at the trip's drop. Kept in the same map
  /// as the pickup time, under a "drop:" key.
  static Future<void> setTripDropArrivedAt(String tripId, DateTime at) async {
    final id = tripId.trim();
    if (id.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final byTrip = _tripProgressMap(prefs.getString(tripPickupArrivedKey));
    byTrip['drop:$id'] = at.toUtc().toIso8601String();
    await prefs.setString(tripPickupArrivedKey, jsonEncode(byTrip));
  }

  static Future<DateTime?> getTripDropArrivedAt(String tripId) async {
    final id = tripId.trim();
    if (id.isEmpty) return null;
    final prefs = await SharedPreferences.getInstance();
    final value = _tripProgressMap(
      prefs.getString(tripPickupArrivedKey),
    )['drop:$id'];
    return DateTime.tryParse(value ?? '')?.toLocal();
  }

  /// The last detention (waiting clock) record the server returned for a
  /// trip. The API has no read route, so this is the only way to restore an
  /// active timer after the screen or app is reopened.
  static Future<void> setTripDetention(
    String tripId,
    Map<String, dynamic> record,
  ) async {
    final id = tripId.trim();
    if (id.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final byTrip = _tripProgressMap(prefs.getString(tripDetentionKey));
    byTrip[id] = jsonEncode(record);
    await prefs.setString(tripDetentionKey, jsonEncode(byTrip));
  }

  static Future<Map<String, dynamic>?> getTripDetention(String tripId) async {
    final id = tripId.trim();
    if (id.isEmpty) return null;
    final prefs = await SharedPreferences.getInstance();
    final value = _tripProgressMap(prefs.getString(tripDetentionKey))[id];
    if (value == null) return null;
    try {
      final decoded = jsonDecode(value);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> removeTripDetention(String tripId) async {
    final id = tripId.trim();
    if (id.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final byTrip = _tripProgressMap(prefs.getString(tripDetentionKey));
    if (byTrip.remove(id) == null) return;
    await prefs.setString(tripDetentionKey, jsonEncode(byTrip));
  }

  static Map<String, String> _tripProgressMap(String? encoded) {
    if (encoded == null || encoded.isEmpty) return <String, String>{};
    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! Map) return <String, String>{};
      return decoded.map(
        (key, value) => MapEntry(key.toString(), value.toString()),
      );
    } catch (_) {
      return <String, String>{};
    }
  }

  // ---------------------------------------------------------------------------
  // Save Login Session
  // ---------------------------------------------------------------------------

  static Future<void> saveSession({
    required String accessToken,
    required String refreshToken,
    Map<String, dynamic>? user,
  }) async {
    await setAccessToken(accessToken);
    await setRefreshToken(refreshToken);

    if (user != null) {
      await saveUser(user);
    }
  }

  // ---------------------------------------------------------------------------
  // Logout
  // ---------------------------------------------------------------------------

  static const _pendingPaymentKey = 'pending_payment_collection';

  /// A delivered trip whose payment the driver has not marked "Received" yet,
  /// kept so the Payment screen reopens after the app is closed.
  static Future<void> setPendingPayment({
    required String tripId,
    required Map<String, dynamic> offerData,
    String? proofPath,
  }) async {
    if (tripId.trim().isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _pendingPaymentKey,
      jsonEncode({
        'tripId': tripId.trim(),
        'offerData': offerData,
        'proofPath': proofPath,
      }, toEncodable: (value) => value.toString()),
    );
  }

  static Future<
    ({String tripId, Map<String, dynamic> offerData, String? proofPath})?
  >
  getPendingPayment() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = jsonDecode(prefs.getString(_pendingPaymentKey) ?? 'null');
      if (value is! Map || value['offerData'] is! Map) return null;
      final tripId = value['tripId']?.toString() ?? '';
      if (tripId.isEmpty) return null;
      return (
        tripId: tripId,
        offerData: Map<String, dynamic>.from(value['offerData'] as Map),
        proofPath: value['proofPath']?.toString(),
      );
    } catch (_) {
      return null;
    }
  }

  /// Forgets the pending payment, only when it is [tripId]'s.
  static Future<void> removePendingPayment(String tripId) async {
    final pending = await getPendingPayment();
    if (pending == null || pending.tripId != tripId.trim()) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_pendingPaymentKey);
  }

  static const _receivedPaymentsKey = 'received_payment_trips';

  /// Remembers that [tripId]'s payment was received on this phone (order
  /// history does not carry the payment status).
  static Future<void> addReceivedPayment(String tripId) async {
    final id = tripId.trim();
    if (id.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final trips = {...?prefs.getStringList(_receivedPaymentsKey), id};
    await prefs.setStringList(_receivedPaymentsKey, trips.toList());
  }

  static Future<bool> isPaymentReceived(String tripId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_receivedPaymentsKey)?.contains(tripId.trim()) ??
        false;
  }

  static const _stopProgressKey = 'trip_stop_progress';

  /// How far each stop of a multi-stop trip got on this phone, by stop id.
  static Future<Map<String, String>> getTripStopProgress(String tripId) async {
    final prefs = await SharedPreferences.getInstance();
    final prefix = '$tripId:';
    return {
      for (final entry in prefs.getStringList(_stopProgressKey) ?? const [])
        if (entry.startsWith(prefix))
          if (entry.substring(prefix.length).split('=') case [
            final stop,
            final status,
          ])
            stop: status,
    };
  }

  static Future<void> setTripStopProgress(
    String tripId,
    String stopId,
    String status,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = <String>[
      for (final entry
          in prefs.getStringList(_stopProgressKey) ?? const <String>[])
        if (!entry.startsWith('$tripId:$stopId=')) entry,
      '$tripId:$stopId=$status',
    ];
    await prefs.setStringList(_stopProgressKey, saved);
  }

  /// Changes each time the session is cleared (logout, expired session), so
  /// providers drop what they hold in memory for that account.
  static final ValueNotifier<int> sessionEnded = ValueNotifier(0);

  static Future<bool> getFlag(String key) async =>
      (await SharedPreferences.getInstance()).getBool(key) ?? false;

  static Future<void> setFlag(String key, bool value) async =>
      (await SharedPreferences.getInstance()).setBool(key, value);

  /// A request answered in the popup over other apps (Accept or View
  /// Detail), left for the app to carry out once it is up.
  static const pendingOverlayActionKey = 'pendingOverlayAction';

  static Future<void> setPendingOverlayAction(String json) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(pendingOverlayActionKey, json);
  }

  /// The left answer, once: read from the disk (another engine wrote it).
  static Future<String?> takePendingOverlayAction() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final value = prefs.getString(pendingOverlayActionKey);
    if (value != null) await prefs.remove(pendingOverlayActionKey);
    return value;
  }

  static Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.remove(accessTokenKey);
    await prefs.remove(refreshTokenKey);
    await prefs.remove(userKey);
    await prefs.remove(driverOnlineKey);
    await prefs.remove(onlineVehicleKey);
    await prefs.remove(_trackedTripKey);
    await prefs.remove(driverSuspendedUntilKey);
    await prefs.remove(tripProgressKey);
    await prefs.remove(nextTripKey);
    await prefs.remove(tripDeliveryOtpKey);
    await prefs.remove(tripOtpAttemptsKey);
    await prefs.remove(_pendingPaymentKey);
    await prefs.remove(_stopProgressKey);
    // This account's choices: the next one starts with the defaults. Language,
    // onboarding and the installation id belong to the phone and stay.
    await prefs.remove(awaitingVehicleKey);
    await prefs.remove(capacityShareKey);
    await prefs.remove(driverSettingsKey);
    sessionEnded.value++;
  }

  // ---------------------------------------------------------------------------
  // Check Login
  // ---------------------------------------------------------------------------

  static Future<bool> isLoggedIn() async {
    final token = await getRefreshToken();
    return token != null && token.isNotEmpty;
  }
}
