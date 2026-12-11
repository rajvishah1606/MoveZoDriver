import '../../../core/services/background_location_service.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/live_trip_activity.dart';
import '../../../core/services/road_route_service.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/shared_preferences.dart';

/// Opens the continuous device position stream used while online.
typedef PositionStreamFactory =
    Stream<Position> Function(LocationSettings settings);

Stream<Position> _geolocatorStream(LocationSettings settings) =>
    Geolocator.getPositionStream(locationSettings: settings);

class DriverHomeProvider extends ChangeNotifier {
  DriverHomeProvider({
    ApiService? apiService,
    PositionStreamFactory positionStreamFactory = _geolocatorStream,
    TargetPlatform? targetPlatform,
  }) : _apiService = apiService ?? ApiService(),
       _positionStream = positionStreamFactory,
       _platform = targetPlatform {
    _onboardingSubscription = DriverOnboardingStatus.incomplete.listen(
      applyOnboardingIncomplete,
    );
    unawaited(_loadSuspension());
    AppPreferences.sessionEnded.addListener(_reset);
  }

  /// Forgets the signed-out account, so the next one starts empty.
  void _reset() {
    stopTracking();
    _suspensionTicker?.cancel();
    _suspensionTicker = null;
    _stopAfterJob = false;
    _suspendedUntil = null;
    _trackedTripId = null;
    _tripDestination = null;
    _lastPosition = null;
    _lastSentPosition = null;
    _lastSentAt = null;
    _onlineVehicleId = null;
    _isOnline = false;
    _isKycVerified = false;
    _isVehicleAdded = false;
    _isBankDetailsAdded = false;
    _errorMessage = null;
    notifyListeners();
  }

  /// While online, a moving driver's location is sent at most this often...
  static const trackingMinInterval = Duration(seconds: 15);

  /// ...or as soon as they have moved this far since the last update.
  static const trackingMinDistanceMeters = 50.0;

  /// A parked driver still reports at least this often so the server keeps
  /// them online and matchable.
  static const trackingHeartbeat = Duration(seconds: 60);

  /// While online with an active trip, its GPS is posted to
  /// `POST /tracking/:tripId/location` this often (customer location + ETA).
  static const tripTrackingInterval = Duration(seconds: 15);

  final ApiService _apiService;
  final PositionStreamFactory _positionStream;
  final TargetPlatform? _platform;
  StreamSubscription<Position>? _trackingSubscription;
  Timer? _trackingHeartbeat;
  Timer? _tripTrackingTimer;
  String? _trackedTripId;

  /// Where the driver is heading now (pickup, then drop), for `etaMinutes`.
  LatLng? _tripDestination;
  bool _isPostingTripLocation = false;
  bool _isPostingTrackedLocation = false;
  Position? _lastSentPosition;
  DateTime? _lastSentAt;
  late final StreamSubscription<Map<String, dynamic>> _onboardingSubscription;
  bool _isOnline = false;
  bool _isKycVerified = false;
  bool _isVehicleAdded = false;
  bool _isBankDetailsAdded = false;
  bool _isUpdatingLocation = false;
  String? _errorMessage;
  Position? _lastPosition;
  DateTime? _suspendedUntil;
  Timer? _suspensionTicker;

  bool get isOnline => _isOnline;

  String? _onlineVehicleId;

  /// The vehicle the driver is online with, as the server last confirmed it;
  /// null while offline.
  String? get onlineVehicleId => _onlineVehicleId;

  /// Grows on each new choice, so a slower reply can't bring the old one back.
  int _vehicleChoice = 0;

  Future<void> loadOnlineVehicle() async =>
      _onlineVehicleId ??= await AppPreferences.getOnlineVehicleId();

  Future<void> _setOnlineVehicle(String? id) async {
    final changed = id != _onlineVehicleId;
    _onlineVehicleId = id;
    await AppPreferences.setOnlineVehicleId(id);
    if (changed) notifyListeners();
  }

  /// Sends the location, with the selected vehicle while online: the server
  /// only offers deliveries of that vehicle's category. [vehicleId] is a new
  /// choice, kept only if the server accepts it.
  Future<dynamic> _postLocation(
    Map<String, dynamic> body, {
    String? vehicleId,
  }) async {
    final choice = _vehicleChoice;
    final session = AppPreferences.sessionEnded.value;
    final online = body['isOnline'] == true;
    final id = online ? vehicleId ?? _onlineVehicleId : null;
    final response = await _apiService.post(ApiEndpoints.driverLocation, {
      ...body,
      if (id != null) 'vehicleId': int.tryParse(id) ?? id,
    }, requiresAuth: true);
    if (choice == _vehicleChoice &&
        session == AppPreferences.sessionEnded.value) {
      final data = response is Map ? response['data'] : null;
      final stillOnline = online && !(data is Map && data['isOnline'] == false);
      await _setOnlineVehicle(
        stillOnline
            ? (data is Map ? data['activeVehicleId']?.toString() : null) ?? id
            : null,
      );
    }
    return response;
  }

  /// Changes the vehicle without going offline. On failure the previous one
  /// stays selected and [errorMessage] says why.
  Future<bool> switchVehicle(String vehicleId) async {
    if (!_isOnline) return false;
    if (_isUpdatingLocation) {
      _errorMessage = 'Unable to update your online status';
      return false;
    }
    _vehicleChoice++;
    return _sendLocation(true, vehicleId: vehicleId);
  }

  bool get canGoOnline =>
      _isKycVerified && _isVehicleAdded && _isBankDetailsAdded;
  bool get isUpdatingLocation => _isUpdatingLocation;

  /// True while continuous location tracking runs (driver online).
  bool get isTracking => _trackingSubscription != null;

  /// Suspended after cancelling an accepted trip: cannot go online or
  /// receive jobs until [suspendedUntil].
  bool get isSuspended =>
      _suspendedUntil != null && DateTime.now().isBefore(_suspendedUntil!);
  DateTime? get suspendedUntil => isSuspended ? _suspendedUntil : null;
  Duration get suspensionRemaining =>
      isSuspended ? _suspendedUntil!.difference(DateTime.now()) : Duration.zero;

  /// Whole minutes left, rounded up (so "1 min" until it actually ends).
  int get suspensionMinutesLeft {
    final seconds = suspensionRemaining.inSeconds;
    return seconds <= 0 ? 0 : (seconds / 60).ceil();
  }

  /// Suspends the driver until [until] and takes them offline. Only the
  /// server suspends: without an end time ahead of now, nothing changes.
  Future<void> suspend({DateTime? until}) async {
    if (until == null || !until.isAfter(DateTime.now())) return;
    final end = until;
    _suspendedUntil = end;
    await AppPreferences.setDriverSuspendedUntil(end);
    _startSuspensionTicker();
    if (_isOnline) {
      // Best effort to tell the server; offline locally either way.
      final told = await _sendLocation(false);
      if (!told) {
        _isOnline = false;
        await AppPreferences.setDriverOnline(false);
      }
      stopTracking();
    }
    notifyListeners();
  }

  /// Follows the server's suspension from the Job Board feed
  /// (`meta.suspension`): [until] when suspended, null once it has ended
  /// or the server lifted it. The backend decides; the local timer never
  /// unlocks rides by itself.
  Future<void> syncSuspension(DateTime? until) async {
    if (until != null) {
      final current = _suspendedUntil;
      // Ignore sub-minute drift between the server and the local clock.
      if (current != null &&
          (current.difference(until).inSeconds).abs() < 60 &&
          isSuspended) {
        return;
      }
      await suspend(until: until);
      return;
    }
    if (_suspendedUntil == null) return;
    _suspensionTicker?.cancel();
    _suspensionTicker = null;
    _suspendedUntil = null;
    await AppPreferences.setDriverSuspendedUntil(null);
    notifyListeners();
  }

  Future<void> _loadSuspension() async {
    final DateTime? until;
    try {
      until = await AppPreferences.getDriverSuspendedUntil();
    } catch (_) {
      return; // Storage unavailable: nothing saved to restore.
    }
    if (until == null) return;
    if (!until.isAfter(DateTime.now())) {
      await AppPreferences.setDriverSuspendedUntil(null);
      return;
    }
    _suspendedUntil = until;
    if (_isOnline) {
      _isOnline = false;
      unawaited(AppPreferences.setDriverOnline(false));
    }
    stopTracking();
    _startSuspensionTicker();
    notifyListeners();
  }

  /// Refreshes the countdown every 30s and lifts the suspension when it ends.
  void _startSuspensionTicker() {
    _suspensionTicker?.cancel();
    _suspensionTicker = Timer.periodic(const Duration(seconds: 30), (timer) {
      if (!isSuspended) {
        timer.cancel();
        _suspensionTicker = null;
        _suspendedUntil = null;
        unawaited(AppPreferences.setDriverSuspendedUntil(null));
      }
      notifyListeners();
    });
  }

  /// Translation keys of the steps still needed to go online.
  List<String> get missingSetup => [
    if (!_isKycVerified) 'kyc_details',
    if (!_isVehicleAdded) 'vehicle_details',
    if (!_isBankDetailsAdded) 'bank_details',
  ];
  String? get errorMessage => _errorMessage;

  /// Geolocator reports `-1` when the device cannot determine a heading.
  /// The location API requires a positive value, so use a safe fallback.
  static double normalizeHeading(double value) =>
      value.isFinite && value > 0 ? value : 1.0;

  /// Which steps are done: the profile's flags (`isKycverified`,
  /// `isVechicleAdded`, `isBankDetailsAdded`). A vehicle or payout account
  /// the driver saved ([vehicleAdded], [bankAdded]) also counts in case its
  /// flag lags behind. KYC counts only when the server says `isKycverified`:
  /// documents verified on the phone are not enough, since the server
  /// refuses rides and trips until it marks the KYC verified.
  void setVerificationState(
    Map<String, dynamic> user, {
    bool vehicleAdded = false,
    bool bankAdded = false,
    bool kycApproved = false,
  }) {
    _isKycVerified =
        kycApproved || _asBool(user['isKycverified'] ?? user['isKycVerified']);
    _isVehicleAdded =
        vehicleAdded ||
        _asBool(user['isVechicleAdded'] ?? user['isVehicleAdded']);
    _isBankDetailsAdded = bankAdded || _asBool(user['isBankDetailsAdded']);
    if (!canGoOnline && _isOnline) {
      _isOnline = false;
      unawaited(AppPreferences.setDriverOnline(false));
      stopTracking();
    }
    notifyListeners();
  }

  /// The server said onboarding is incomplete (403
  /// DRIVER_ONBOARDING_INCOMPLETE): its flags win, and a driver who can't
  /// be online is taken offline.
  void applyOnboardingIncomplete(Map<String, dynamic> details) {
    bool flag(List<String> keys, bool current) {
      for (final key in keys) {
        if (details.containsKey(key)) return _asBool(details[key]);
      }
      return current;
    }

    _isKycVerified = flag(['isKycverified', 'isKycVerified'], _isKycVerified);
    _isVehicleAdded = flag([
      'isVechicleAdded',
      'isVehicleAdded',
    ], _isVehicleAdded);
    _isBankDetailsAdded = flag(['isBankDetailsAdded'], _isBankDetailsAdded);
    if (!canGoOnline && _isOnline) {
      _isOnline = false;
      unawaited(AppPreferences.setDriverOnline(false));
      stopTracking();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    AppPreferences.sessionEnded.removeListener(_reset);
    _onboardingSubscription.cancel();
    _suspensionTicker?.cancel();
    stopTracking(keepBackground: true);
    super.dispose();
  }

  void setInitialOnline(dynamic value) {
    if (value is bool) {
      _isOnline = canGoOnline && !isSuspended && value;
      notifyListeners();
    }
  }

  bool _stopAfterJob = false;

  /// During a job the online switch means "no new requests after this one":
  /// the job carries on, and the driver goes offline after it.
  bool get stopAfterJob => _stopAfterJob;

  Future<void> loadStopAfterJob() async {
    final stored = await AppPreferences.getStopAfterJob();
    if (stored == _stopAfterJob) return;
    _stopAfterJob = stored;
    notifyListeners();
  }

  Future<void> setStopAfterJob(bool value) async {
    if (value != _stopAfterJob) {
      _stopAfterJob = value;
      notifyListeners();
    }
    await AppPreferences.setStopAfterJob(value);
  }

  Future<bool> updateOnline(bool value, {String? vehicleId}) async {
    if (_isUpdatingLocation) return false;
    if (value && !canGoOnline) {
      _isOnline = false;
      _errorMessage =
          'Complete KYC, vehicle and bank details before going online';
      notifyListeners();
      return false;
    }
    if (value && isSuspended) {
      _isOnline = false;
      _errorMessage = 'account_suspended_body';
      notifyListeners();
      return false;
    }
    _vehicleChoice++;
    final sent = await _sendLocation(value, vehicleId: vehicleId);
    // Offline now: nothing left to stop.
    if (sent && !value) await setStopAfterJob(false);
    return sent;
  }

  /// Sends a fresh GPS fix right now, regardless of the tracking throttle.
  /// Call it before actions the server checks against the driver's latest
  /// location (e.g. confirming arrival at the drop), which fail with 409
  /// "A recent driver GPS location is required" when the last fix is stale.
  /// The driver is on an active trip, so this also keeps them online.
  ///
  /// With [tripId], the fix is also posted to that trip's tracking feed.
  Future<bool> sendFreshLocation({String? tripId}) async {
    final sent = await _sendLocation(true, notifyStart: false);
    final id = tripId ?? _trackedTripId;
    if (!sent || id == null) return sent;
    final position = _lastPosition;
    if (position == null) return false;
    return _postTripLocation(id, position, reportErrors: true);
  }

  /// Active trip whose GPS is posted every [tripTrackingInterval] while online.
  String? get trackedTripId => _trackedTripId;

  /// Starts (or with null stops) the trip tracking feed. Sends once
  /// immediately when the trip changes. [destination] is the next stop the
  /// ETA is measured to. Safe to call repeatedly.
  void trackTrip(String? tripId, {LatLng? destination}) {
    final id = (tripId?.trim().isEmpty ?? true) ? null : tripId!.trim();
    _tripDestination = id == null ? null : destination;
    if (id == _trackedTripId) return;
    unawaited(AppPreferences.setTrackedTripId(id));
    _trackedTripId = id;
    _restartTripTracking();
  }

  void _restartTripTracking() {
    _tripTrackingTimer?.cancel();
    _tripTrackingTimer = null;
    if (_trackedTripId == null || !_isOnline) return;
    unawaited(_sendTripLocation());
    _tripTrackingTimer = Timer.periodic(
      tripTrackingInterval,
      (_) => unawaited(_sendTripLocation()),
    );
  }

  Future<void> _sendTripLocation() async {
    final id = _trackedTripId;
    if (id == null || !_isOnline || _isPostingTripLocation) return;
    final Position position;
    try {
      position = await _currentPosition();
    } catch (error) {
      return;
    }
    _lastPosition = position;
    await _postTripLocation(id, position);
  }

  /// Posts [position] to the trip tracking feed. Returns false on failure,
  /// with [reportErrors] it also stores the message in [errorMessage].
  Future<bool> _postTripLocation(
    String tripId,
    Position position, {
    bool reportErrors = false,
  }) async {
    _isPostingTripLocation = true;
    try {
      final eta = await _etaMinutes(position);
      await _apiService.post(ApiEndpoints.tripTrackingLocation(tripId), {
        'latitude': position.latitude,
        'longitude': position.longitude,
        'heading': normalizeHeading(position.heading),
        // Geolocator reports m/s, and -1 / 0 when unknown.
        'speedKph': position.speed > 0
            ? double.parse((position.speed * 3.6).toStringAsFixed(1))
            : 0,
        if (eta != null) 'etaMinutes': eta,
        if (position.accuracy > 0)
          'accuracyMeters': double.parse(position.accuracy.toStringAsFixed(1)),
      }, requiresAuth: true);
      unawaited(AppPreferences.markLocationSent(trip: true));
      return true;
    } on ApiException catch (error) {
      if (reportErrors) {
        _errorMessage = error.message;
        notifyListeners();
      }
      if (error.statusCode == 401) await goOfflineLocally();
      return false;
    } catch (error) {
      return false;
    } finally {
      _isPostingTripLocation = false;
    }
  }

  /// Minutes to the next stop by road (OSRM), or a straight-line estimate
  /// when the router can't be reached. Null when the stop isn't known.
  Future<int?> _etaMinutes(Position position) async {
    final destination = _tripDestination;
    if (destination == null) return null;
    final source = LatLng(position.latitude, position.longitude);
    RoadRouteResult? route;
    try {
      route = await RoadRouteService.route(
        source: source,
        destination: destination,
      ).timeout(const Duration(seconds: 8));
    } catch (_) {
      route = null;
    }
    route ??= RoadRouteService.straightLine(source, destination);
    final minutes = (route.durationSeconds / 60).ceil();
    unawaited(LiveTripActivity.instance.setEta(minutes));
    return minutes;
  }

  Future<bool> refreshOnlineLocation() async {
    if (!canGoOnline || isSuspended || !_isOnline || _isUpdatingLocation) {
      return false;
    }
    return _sendLocation(true, notifyStart: false);
  }

  Future<bool> _sendLocation(
    bool value, {
    bool notifyStart = true,
    String? vehicleId,
  }) async {
    _isUpdatingLocation = true;
    _errorMessage = null;
    if (notifyStart) notifyListeners();
    final session = AppPreferences.sessionEnded.value;
    try {
      final position = await _currentPosition();
      _lastPosition = position;
      final heading = normalizeHeading(position.heading);
      final response = await _postLocation({
        'lat': position.latitude,
        'lng': position.longitude,
        'heading': heading,
        'isOnline': value,
      }, vehicleId: vehicleId);
      // Logged out while sending: stay offline.
      if (session != AppPreferences.sessionEnded.value) return false;
      final data = response is Map ? response['data'] : null;
      _isOnline = data is Map && data['isOnline'] is bool
          ? data['isOnline'] as bool
          : value;
      await AppPreferences.setDriverOnline(_isOnline);
      _markSent(position);
      if (_isOnline) {
        startTracking();
      } else {
        stopTracking();
      }
      return true;
    } on ApiException catch (error) {
      _errorMessage = error.message;
      return false;
    } on LocationServiceDisabledException {
      _errorMessage = 'Please enable location services';
      return false;
    } on PermissionDeniedException {
      _errorMessage = 'Location permission is required to go online';
      return false;
    } catch (_) {
      _errorMessage = 'Unable to update your online status';
      return false;
    } finally {
      _isUpdatingLocation = false;
      notifyListeners();
    }
  }

  /// Location settings for tracking that keeps running in the background.
  ///
  /// Android runs it as a foreground service with an ongoing notification;
  /// iOS keeps background updates on (blue location indicator). Both work
  /// with the "while using the app" permission because tracking starts while
  /// the app is open, so "Allow all the time" is not needed.
  LocationSettings trackingSettings() {
    final platform = _platform ?? defaultTargetPlatform;
    if (!kIsWeb && platform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
        intervalDuration: trackingMinInterval,
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: "You're online",
          notificationText:
              'Movezo Partner is sharing your location to find nearby trips.',
          notificationChannelName: 'Online location',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }
    if (!kIsWeb &&
        (platform == TargetPlatform.iOS || platform == TargetPlatform.macOS)) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
        activityType: ActivityType.automotiveNavigation,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
        allowBackgroundLocationUpdates: true,
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 10,
    );
  }

  /// Starts continuous tracking while online (no-op if already running).
  void startTracking() {
    if (_trackingSubscription != null || !_isOnline) return;
    unawaited(BackgroundLocationService.start());
    _trackingSubscription = _positionStream(trackingSettings()).listen(
      _onTrackedPosition,
      onError: (Object error) {
        // e.g. permission revoked or location switched off: the heartbeat
        // keeps retrying and reports the problem through errorMessage.
      },
    );
    _trackingHeartbeat?.cancel();
    _trackingHeartbeat = Timer.periodic(trackingHeartbeat, (_) {
      final last = _lastSentAt;
      if (last != null && DateTime.now().difference(last) < trackingHeartbeat) {
        return;
      }
      unawaited(refreshOnlineLocation());
    });
    _restartTripTracking();
    notifyListeners();
  }

  /// Goes offline on this device only (logout, expired session): stops
  /// tracking without calling the API.
  Future<void> goOfflineLocally() async {
    await setStopAfterJob(false);
    stopTracking();
    _vehicleChoice++;
    await _setOnlineVehicle(null);
    if (_isOnline) {
      _isOnline = false;
      notifyListeners();
    }
    await AppPreferences.setDriverOnline(false);
  }

  /// Stops tracking and the Android foreground-service notification.
  /// [keepBackground] leaves the closed-app service running: the provider
  /// going away is not the driver going offline.
  void stopTracking({bool keepBackground = false}) {
    if (!keepBackground) unawaited(BackgroundLocationService.stop());
    final wasTracking = _trackingSubscription != null;
    unawaited(_trackingSubscription?.cancel());
    _trackingSubscription = null;
    _trackingHeartbeat?.cancel();
    _trackingHeartbeat = null;
    _tripTrackingTimer?.cancel();
    _tripTrackingTimer = null;
    if (wasTracking) notifyListeners();
  }

  void _markSent(Position position) {
    _lastSentPosition = position;
    _lastSentAt = DateTime.now();
    unawaited(AppPreferences.markLocationSent());
  }

  /// Whether a new fix is worth sending: far enough from the last sent one,
  /// or the minimum interval has passed.
  @visibleForTesting
  bool shouldSendTracked(Position position, DateTime now) {
    final lastAt = _lastSentAt;
    final lastPosition = _lastSentPosition;
    if (lastAt == null || lastPosition == null) return true;
    if (now.difference(lastAt) >= trackingMinInterval) return true;
    return Geolocator.distanceBetween(
          lastPosition.latitude,
          lastPosition.longitude,
          position.latitude,
          position.longitude,
        ) >=
        trackingMinDistanceMeters;
  }

  Future<void> _onTrackedPosition(Position position) async {
    _lastPosition = position;
    if (!_isOnline ||
        _isUpdatingLocation ||
        _isPostingTrackedLocation ||
        !shouldSendTracked(position, DateTime.now())) {
      return;
    }
    _isPostingTrackedLocation = true;
    try {
      final response = await _postLocation({
        'lat': position.latitude,
        'lng': position.longitude,
        'heading': normalizeHeading(position.heading),
        'isOnline': true,
      });
      _markSent(position);
      final data = response is Map ? response['data'] : null;
      if (data is Map && data['isOnline'] == false) {
        // The server took the driver offline.
        _isOnline = false;
        await AppPreferences.setDriverOnline(false);
        stopTracking();
        notifyListeners();
      }
    } on ApiException catch (error) {
      // Logged out or session expired: stop instead of retrying forever.
      if (error.statusCode == 401) await goOfflineLocally();
    } catch (error) {
    } finally {
      _isPostingTrackedLocation = false;
    }
  }

  bool _asBool(dynamic value) {
    if (value is bool) return value;
    return value?.toString().toLowerCase() == 'true';
  }

  Future<Position> _currentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationServiceDisabledException();
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const PermissionDeniedException('Location permission denied');
    }
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } on TimeoutException {
      final cached = _lastPosition ?? await Geolocator.getLastKnownPosition();
      if (cached != null) return cached;
      rethrow;
    }
  }
}
