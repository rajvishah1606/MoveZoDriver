import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/driver_socket_service.dart';
import '../../../core/services/push_notification_service.dart';
import '../../trip_module/models/trip_offer_data.dart';
import '../../shifting/provider/shifting_driver_provider.dart';
import '../widgets/driver_request_overlay.dart';
import '../widgets/request_closed_overlay.dart';
import '../../../core/services/shared_preferences.dart';

class DriverSocketProvider extends ChangeNotifier {
  DriverSocketProvider({
    DriverSocketService? socketService,
    ApiService? apiService,
  }) : _socketService = socketService ?? DriverSocketService(),
       _apiService = apiService ?? ApiService() {
    shifting = ShiftingDriverProvider(
      apiService: _apiService,
      events: _socketService.shiftingEvents,
    );
    shifting.addListener(notifyListeners);
    AppPreferences.sessionEnded.addListener(_reset);
    _appEvents = _socketService.appEvents.listen(_announce);
  }

  late final StreamSubscription<({String event, Map<String, dynamic> data})>
  _appEvents;

  /// Grows when the server says a load or bid of this driver was accepted.
  final ValueNotifier<int> acceptedTick = ValueNotifier(0);

  /// Notifies the driver of a server event, in the app or as a banner.
  /// The queued trip the server just made active (`trip:next_activated`).
  final ValueNotifier<String?> nextActivated = ValueNotifier(null);

  void _announce(({String event, Map<String, dynamic> data}) message) {
    if (message.event == 'trip:next_activated') {
      final trip = message.data['trip'];
      nextActivated.value =
          (message.data['tripId'] ?? (trip is Map ? trip['id'] : null) ?? '')
              .toString();
    }
    // The customer changed the load (Search again, new route): not news
    // for the driver, it is offered again.
    if (message.event == 'load:cancelled' &&
        '${message.data['reason'] ?? ''}'.contains('updated')) {
      return;
    }
    // About the request on screen: its popup or "Job taken" card says it.
    final loadId = _extractLoadId(message.data);
    final onScreen =
        message.event.startsWith('load:') &&
        (_isSubmitting ||
            DriverRequestOverlay.requestOnScreen.value ||
            (loadId.isNotEmpty && _offer?['loadId']?.toString() == loadId));
    unawaited(
      PushNotificationService.instance.handleSocketEvent(
        message.event,
        message.data,
        explainedOnScreen: onScreen,
      ),
    );
  }

  /// Forgets the signed-out account, so the next one starts empty.
  void _reset() {
    _offer = null;
    _dismissReason = null;
    _errorMessage = null;
    _submitClosedKind = null;
    _loadingLoadId = null;
    _allowFallbackForLoading = false;
    _isLoadingOffer = false;
    _isSubmitting = false;
    _tripStatuses.clear();
    _tripData.clear();
    _cancelledLoads.clear();
    _latestTripId = null;
    _latestTripStatus = null;
    // Closes the socket opened with the old token, and the shifting jobs.
    disconnect();
  }

  late final ShiftingDriverProvider shifting;

  final DriverSocketService _socketService;
  DriverSocketService get chatSocket => _socketService;
  final ApiService _apiService;

  bool _isConnected = false;
  bool _isLoadingOffer = false;
  bool _isSubmitting = false;
  Map<String, dynamic>? _offer;
  String? _dismissReason;
  String? _errorMessage;
  String? _loadingLoadId;
  bool _allowFallbackForLoading = false;
  final Map<String, String> _tripStatuses = {};
  final Set<String> _cancelledLoads = {};

  /// The customer cancelled this load (`load:cancelled`).
  bool isLoadCancelled(String loadId) =>
      _cancelledLoads.contains(loadId.trim());
  final Map<String, Map<String, dynamic>> _tripData = {};

  Map<String, dynamic> dataForTrip(
    String tripId,
    Map<String, dynamic> initial,
  ) => TripOfferData.mergeData(
    TripOfferData(initial).raw,
    _tripData[tripId.trim()] ?? const {},
  );
  String? _latestTripId;
  String? _latestTripStatus;

  bool get isConnected => _isConnected;
  bool get isLoadingOffer => _isLoadingOffer;
  bool get isSubmitting => _isSubmitting;
  Map<String, dynamic>? get offer => _offer;
  String? get dismissReason => _dismissReason;
  String? get errorMessage => _errorMessage;
  String? get latestTripId => _latestTripId;
  String? get latestTripStatus => _latestTripStatus;

  String? statusForTrip(String tripId) {
    final normalizedId = tripId.trim();
    if (normalizedId.isEmpty) return null;
    return _tripStatuses[normalizedId] ??
        (_latestTripId == normalizedId ? _latestTripStatus : null);
  }

  int? stepForTrip(String tripId) => tripStep(statusForTrip(tripId));

  String? uiStatusForTrip(String tripId) =>
      _tripData[tripId.trim()]?['uiStatus']?.toString();

  static String uiStatusForLifecycle(String value) =>
      switch (_normalizeStatus(value)) {
        'assigned' ||
        'arriving' ||
        'arriving_pickup' ||
        'at_pickup' ||
        'picked_up' => 'assigned',
        'in_transit' || 'at_stop' || 'reached_destination' => 'in_transit',
        'completed' => 'delivered',
        'cancelled' => 'cancelled',
        _ => _normalizeStatus(value),
      };

  static int? tripStep(String? value) {
    final status = _normalizeStatus(value);
    if (status.isEmpty) return null;
    if (status.contains('deliver') || status.contains('complete')) return 4;
    if (const {
      'reached',
      'reached_destination',
      'at_drop',
      'arrived_at_drop',
    }.contains(status)) {
      return 3;
    }
    if (const {
      'in_transit',
      'at_stop',
      'started',
      'on_trip',
    }.contains(status)) {
      return 2;
    }
    if (const {
          'accepted',
          'assigned',
          'arriving',
          'arriving_pickup',
          'picked_up',
          'driver_assigned',
          'arrived',
          'at_pickup',
          'pickup_arrived',
        }.contains(status) ||
        status.contains('loading') ||
        status.contains('otp_verified') ||
        status.contains('checklist')) {
      return 1;
    }
    if (const {'booked', 'pending', 'created', 'confirmed'}.contains(status)) {
      return 0;
    }
    return null;
  }

  Future<void> connect() async {
    if (_socketService.isConnected) return;
    await _socketService.connect(
      onConnected: () {
        _isConnected = true;
        _errorMessage = null;
        notifyListeners();
      },

      onDisconnected: () {
        _isConnected = false;
        notifyListeners();
      },
      onPong: (_) {},
      onBookingStatus: _handleBookingStatus,
      onTripStatus: _handleTripStatus,
      onLoadOffer: _handleLoadOffer,
      onLoadAccepted: (data) {
        _handleTripStatus(data);
        _dismissOffer('accepted');
        // load:accepted / bid:accepted: Upcoming is read again. Never a
        // navigation: a scheduled job waits there until its start window.
        acceptedTick.value++;
      },
      // DA-15: normalised to taken / expired / customer cancelled.
      onLoadUnavailable: (data) => _dismissOffer(
        RequestClosedKind.fromReason(
          data['reason']?.toString() ?? 'unavailable',
        ).reasonKey,
      ),
      onLoadCancelled: (data) {
        // An accepted job's customer cancelling reaches the trip screens
        // through this (see [isLoadCancelled]); an offer is just dismissed.
        final cancelledId = _extractLoadId(data);
        final reason = data['reason']?.toString() ?? 'cancelled';
        // "load_updated_by_customer": Search again or a new route. Not a
        // cancellation: the load is offered again straight away.
        final updated = reason.contains('updated');
        if (cancelledId.isNotEmpty && !updated) {
          _cancelledLoads.add(cancelledId);
        }
        // Another load's news leaves the request on screen alone.
        if (cancelledId.isNotEmpty &&
            _loadId.isNotEmpty &&
            cancelledId != _loadId) {
          return;
        }
        _dismissOffer(
          updated
              ? requestUpdatedReason
              : RequestClosedKind.fromReason(
                  reason,
                  cancelledEvent: true,
                ).reasonKey,
        );
      },
      onError: (data) {
        _errorMessage =
            data['message']?.toString() ?? 'Socket connection failed';
        notifyListeners();
      },
    );
  }

  void _handleBookingStatus(Map<String, dynamic> event) {
    // booking:status belongs to the customer namespace according to the
    // Socket.IO contract. Keep this compatibility path for older backends,
    // but only use it to fetch the authoritative driver offer.
    final normalized = _normalizeOfferPayload(event);
    final status = normalized['status']?.toString().toLowerCase().trim();
    if (_isTerminalStatus(status)) return;
    _loadCompleteOffer(normalized, allowEventFallback: false);
  }

  void _handleLoadOffer(Map<String, dynamic> event) {
    final normalized = _normalizeOfferPayload(event);
    _loadCompleteOffer(
      normalized,
      allowEventFallback: _hasDisplayDetails(normalized),
    );
  }

  /// Sends an FCM load offer through the same authoritative REST lookup used
  /// by Socket.IO so the existing New Request UI receives identical data.
  void handlePushOffer(Map<String, dynamic> event) {
    final normalized = _normalizeOfferPayload(event);
    final loadId = _extractLoadId(normalized);
    if (loadId.isEmpty) {
      return;
    }
    if (_loadingLoadId == loadId || _offer?['loadId']?.toString() == loadId) {
      return;
    }
    _loadCompleteOffer(
      normalized,
      allowEventFallback: _hasDisplayDetails(normalized),
    );
  }

  void _handleTripStatus(Map<String, dynamic> event) {
    final normalized = _normalizeOfferPayload(event);
    final trip = normalized['trip'] is Map
        ? Map<String, dynamic>.from(normalized['trip'] as Map)
        : const <String, dynamic>{};
    final tripId = _firstText([
      normalized['tripId'],
      normalized['trip_id'],
      trip['tripId'],
      trip['id'],
    ]);
    final status = _normalizeStatus(
      _firstText([
        normalized['status'] is String ? normalized['status'] : null,
        normalized['tripStatus'],
        normalized['trip_status'],
        trip['status'],
        normalized['status'],
      ]),
    );
    if (tripId.isEmpty) {
      return;
    }
    _tripData[tripId] = TripOfferData.mergeData(
      _tripData[tripId] ?? const {},
      normalized,
    );
    if (status.isEmpty) {
      notifyListeners();
      return;
    }
    _latestTripId = tripId;
    _latestTripStatus = status;
    _tripStatuses[tripId] = status;
    _tripData[tripId]!['tripStatus'] = status;
    _tripData[tripId]!['uiStatus'] = _firstText([
      normalized['uiStatus'],
      uiStatusForLifecycle(status),
    ]);
    notifyListeners();
  }

  static String _firstText(Iterable<dynamic> values) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return '';
  }

  static String _normalizeStatus(String? value) =>
      (value ?? '').trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');

  Future<void> _loadCompleteOffer(
    Map<String, dynamic> event, {
    required bool allowEventFallback,
  }) async {
    final normalizedEvent = _normalizeOfferPayload(event);
    final loadId = _extractLoadId(event);
    if (loadId.isEmpty) {
      return;
    }
    if (_loadingLoadId == loadId) {
      _allowFallbackForLoading = _allowFallbackForLoading || allowEventFallback;
      if (allowEventFallback) {
        _offer = {...?_offer, ...normalizedEvent, 'loadId': loadId};
      }
      return;
    }
    _loadingLoadId = loadId;
    _allowFallbackForLoading = allowEventFallback;
    _dismissReason = null;
    _offer = allowEventFallback ? {...normalizedEvent, 'loadId': loadId} : null;
    _isLoadingOffer = true;
    _errorMessage = null;
    notifyListeners();
    final session = AppPreferences.sessionEnded.value;
    try {
      final response = await _apiService.get(
        ApiEndpoints.loadOffer(loadId),
        requiresAuth: true,
      );
      if (response is! Map || response['data'] is! Map) {
        throw ApiException(
          statusCode: 0,
          message: 'Invalid load offer response',
        );
      }
      final completeOffer = _normalizeOfferPayload(
        Map<String, dynamic>.from(response['data'] as Map),
      );
      _offer = {...normalizedEvent, ...completeOffer, 'loadId': loadId};
    } on ApiException catch (error) {
      _errorMessage = error.message;
      if (!_allowFallbackForLoading) _offer = null;
    } catch (_) {
      _errorMessage = 'Unable to load the request details';
      if (!_allowFallbackForLoading) _offer = null;
    } finally {
      _loadingLoadId = null;
      _allowFallbackForLoading = false;
      _isLoadingOffer = false;
      // Logged out while loading: the offer was the old account's.
      if (session != AppPreferences.sessionEnded.value) _offer = null;
      notifyListeners();
    }
  }

  Map<String, dynamic> _normalizeOfferPayload(Map<String, dynamic> source) {
    final normalized = <String, dynamic>{};
    final visited = <Map<dynamic, dynamic>>{};

    void merge(dynamic value) {
      if (value is! Map || visited.contains(value)) return;
      visited.add(value);
      final map = Map<String, dynamic>.from(value);

      // Socket and REST responses have used these wrapper keys at different
      // times. Merge wrapper values first so the nearest/top-level value wins.
      for (final key in const [
        'data',
        'payload',
        'booking',
        'request',
        'trip',
        'load',
        'offerData',
      ]) {
        merge(map[key]);
      }
      normalized.addAll(map);
    }

    merge(source);
    final loadId = _extractLoadId(source);
    if (loadId.isNotEmpty) normalized['loadId'] = loadId;
    return normalized;
  }

  String _extractLoadId(Map<String, dynamic> source) {
    String find(dynamic value, {bool insideLoad = false}) {
      if (value is! Map) return '';
      final map = Map<String, dynamic>.from(value);
      for (final key in const ['loadId', 'load_id']) {
        final id = map[key]?.toString().trim() ?? '';
        if (id.isNotEmpty) return id;
      }
      if (insideLoad) {
        final id = map['id']?.toString().trim() ?? '';
        if (id.isNotEmpty) return id;
      }
      for (final entry in map.entries) {
        final id = find(entry.value, insideLoad: entry.key == 'load');
        if (id.isNotEmpty) return id;
      }
      return '';
    }

    return find(source);
  }

  bool _hasDisplayDetails(Map<String, dynamic> offer) =>
      offer['route'] is Map ||
      offer['shipment'] is Map ||
      offer['fare'] is Map ||
      offer['customer'] is Map ||
      offer['pickup'] is Map ||
      offer['drop'] is Map;

  bool _isTerminalStatus(String? status) => const {
    'accepted',
    'assigned',
    'cancelled',
    'completed',
    'expired',
    'rejected',
    'unavailable',
  }.contains(status);

  Future<bool> accept({required String vehicleId}) async {
    final loadId = _loadId;
    if (loadId.isEmpty || vehicleId.isEmpty) return false;
    return _submit(
      () => _apiService.post(ApiEndpoints.acceptLoad(loadId), {
        'vehicleId': int.tryParse(vehicleId) ?? vehicleId,
      }, requiresAuth: true),
    );
  }

  Future<bool> reject({String reason = 'not_interested'}) async {
    final loadId = _loadId;
    if (loadId.isEmpty) return false;
    return _submit(
      () => _apiService.post(ApiEndpoints.rejectLoad(loadId), {
        'reason': reason,
      }, requiresAuth: true),
    );
  }

  /// Set when the last accept/decline failed because the request was
  /// already gone (taken, expired or cancelled); null otherwise.
  RequestClosedKind? _submitClosedKind;
  RequestClosedKind? get submitClosedKind => _submitClosedKind;

  Future<bool> _submit(Future<dynamic> Function() request) async {
    _isSubmitting = true;
    _errorMessage = null;
    _submitClosedKind = null;
    notifyListeners();
    try {
      await request();
      _offer = null;
      return true;
    } on ApiException catch (error) {
      _errorMessage = error.message;
      _submitClosedKind = RequestClosedKind.fromApiError(
        statusCode: error.statusCode,
        errorCode: error.errorCode,
        message: error.message,
      );
      return false;
    } catch (_) {
      _errorMessage = 'Unable to update the request';
      return false;
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  /// Why an offer whose countdown ran out here is closed on the server, or
  /// null when it is still open or the server can't say.
  Future<RequestClosedKind?> whyOfferClosed(String loadId) async {
    if (loadId.isEmpty) return null;
    try {
      final response = await _apiService.get(
        ApiEndpoints.loadOffer(loadId),
        requiresAuth: true,
      );
      final data = response is Map ? response['data'] : null;
      if (data is! Map) return null;
      final offer = data['offer'] is Map ? data['offer'] as Map : data;
      final left = int.tryParse('${offer['remainingSeconds'] ?? ''}');
      return left != null && left <= 0 ? RequestClosedKind.expired : null;
    } on ApiException catch (error) {
      return RequestClosedKind.fromApiError(
        statusCode: error.statusCode,
        errorCode: error.errorCode,
        message: error.message,
      );
    } catch (_) {
      return null;
    }
  }

  String get _loadId => _offer?['loadId']?.toString() ?? '';

  void _dismissOffer(String reason) {
    _offer = null;
    _dismissReason = reason;
    notifyListeners();
  }

  void clearDismissReason() => _dismissReason = null;

  /// [dismissReason] when the customer changed the load: it comes again.
  static const requestUpdatedReason = 'request_updated';

  void clearOffer() {
    _offer = null;
    notifyListeners();
  }

  void disconnect() {
    _socketService.disconnect();
    shifting.reset();
    // Offline: no delivery request is left waiting.
    _offer = null;
    _isConnected = false;
    notifyListeners();
  }

  @override
  void dispose() {
    AppPreferences.sessionEnded.removeListener(_reset);
    _appEvents.cancel();
    shifting.removeListener(notifyListeners);
    shifting.dispose();
    _socketService.disconnect();
    super.dispose();
  }
}
