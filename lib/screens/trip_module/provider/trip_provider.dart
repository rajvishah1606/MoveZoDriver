import 'package:easy_localization/easy_localization.dart';
import '../../../core/services/scheduled_job_limit.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../../core/utils/app_log.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/auth_session_manager.dart';
import '../../../core/services/shared_preferences.dart';
import '../../orders/models/driver_bid.dart';
import '../data/bid_repository.dart';
import '../models/trip_detention.dart';
import '../models/trip_offer_data.dart';
import '../../../core/services/scheduled_job_reminders.dart';
import '../models/scheduled_start.dart';
import '../../driver/widgets/request_closed_overlay.dart';

enum TripResumeStage {
  pickupDirection,
  pickupOtp,
  loadingChecklist,
  liveTracking,
  receiverVerification,
  deliveryVerification,
  completed,
}

extension TripResumeStageValue on TripResumeStage {
  String get storageValue => name;
}

class TripProvider extends ChangeNotifier {
  TripProvider({ApiService? apiService})
    : _apiService = apiService ?? ApiService() {
    AppPreferences.sessionEnded.addListener(_reset);
  }

  /// Forgets the signed-out account, so the next one starts empty.
  void _reset() {
    _ordersGeneration++;
    _loadingProofs.clear();
    _isLoading = false;
    _isLoadingOrders = false;
    _ordersLoad = null;
    _isLoadingMoreOrders = false;
    _loadMoreFailed = false;
    _errorMessage = null;
    _ordersErrorMessage = null;
    _tripDetailsError = null;
    _tripId = null;
    _activeTrip = null;
    _epodResult = {};
    _completionResult = {};
    _deliveryOtpResendResult = {};
    _tripHistory = [];
    _upcomingOrders = [];
    _startedPickups.clear();
    _activeOrders = [];
    _nextTripId = null;
    _nextTripData = null;
    _nextTripStatus = null;
    _finishingTrip = false;
    _finishedOrders = [];
    _myBids = [];
    _historyPage.clear();
    _historyHasMore.clear();
    _driverCancelled.clear();
    _tripStops.clear();
    _stopsLoaded.clear();
    _stopsFailed.clear();
    _stopProgress.clear();
    _cancelledElsewhere.clear();
    _cancellationAnnounced.clear();
    _lastSuspendedUntil = null;
    _lastCancelMessage = null;
    _detention.clear();
    _detentionBusy.clear();
    _acceptClosedKind = null;
    _pickupArrivedAt.clear();
    _pickupOtpAttemptsLeft.clear();
    _deliveryOtpAttemptsLeft.clear();
    _pickupOtpWrong = false;
    notifyListeners();
  }

  @override
  void dispose() {
    AppPreferences.sessionEnded.removeListener(_reset);
    super.dispose();
  }

  late final ApiBidRepository bids = ApiBidRepository(apiService: _apiService);

  static const maximumImageBytes = 500 * 1024;
  final ApiService _apiService;
  final List<XFile> _loadingProofs = [];
  bool _isLoading = false;
  bool _isLoadingOrders = false;
  String? _errorMessage;
  String? _ordersErrorMessage;
  String? _tripId;
  Map<String, dynamic>? _activeTrip;
  Map<String, dynamic> _epodResult = {};
  Map<String, dynamic> _completionResult = {};
  Map<String, dynamic> _deliveryOtpResendResult = {};
  String? _tripDetailsError;
  String? get tripDetailsError => _tripDetailsError;
  Map<String, dynamic> get deliveryOtpResendResult =>
      Map.unmodifiable(_deliveryOtpResendResult);
  List<Map<String, dynamic>> _tripHistory = [];
  List<Map<String, dynamic>> _upcomingOrders = [];
  List<Map<String, dynamic>> _activeOrders = [];
  List<Map<String, dynamic>> _finishedOrders = [];
  List<DriverBid> _myBids = [];

  /// Scheduled jobs the driver has started on this phone.
  final Set<String> _startedPickups = {};

  bool _isWaiting(Map<String, dynamic> data) =>
      ScheduledStart.isWaiting(data, started: _startedPickups);

  /// [_activeTrip], unless it is a scheduled job still waiting to start or
  /// the next trip reserved behind the one in progress.
  Map<String, dynamic>? get _liveTrip {
    final trip = _activeTrip;
    return trip == null || _isWaiting(trip) || isNextTrip(trip) ? null : trip;
  }

  // --- Next trip: accepted while another trip is in progress ------------

  /// The trip reserved to start once the current one is delivered and its
  /// payment received, and what was known of it when it was accepted.
  String? _nextTripId;
  Map<String, dynamic>? _nextTripData;

  /// Whether [data] is the reserved next trip.
  bool isNextTrip(Map<String, dynamic> data) =>
      _nextTripId != null && _idOf(data) == _nextTripId;

  /// The next trip's status as the trip itself last reported it.
  String? _nextTripStatus;

  static String _statusOf(Map<String, dynamic>? data) =>
      '${data?['tripStatus'] ?? data?['status'] ?? ''}'.trim().toLowerCase();

  /// The server holds the next trip as `queued`: only then can it be
  /// cancelled without a penalty.
  bool get nextTripQueued =>
      _nextTripId != null &&
      (_nextTripStatus ?? _statusOf(nextTrip)) == 'queued';

  /// Asks the server for the next trip's status. Null when it can't say.
  Future<String?> _refreshNextTripStatus() async {
    final id = _nextTripId;
    if (id == null) return null;
    try {
      final trip = _activeTripFrom(
        await _apiService.get(ApiEndpoints.tripDetails(id), requiresAuth: true),
      );
      final status = _statusOf(trip);
      if (status.isEmpty || id != _nextTripId) return null;
      _nextTripStatus = status;
      notifyListeners();
      return status;
    } catch (_) {
      return null;
    }
  }

  /// Reads the next trip's status again (the Upcoming Order panel opened);
  /// one its customer cancelled meanwhile is forgotten.
  Future<void> refreshNextTrip() async {
    final id = _nextTripId;
    final status = await _refreshNextTripStatus();
    if (id != null && status != null && status.startsWith('cancel')) {
      await _removeNextTrip(id);
    }
  }

  /// The current trip was just delivered and its payment or earnings screen
  /// is still open: the next trip starts when the driver leaves it, see
  /// [startNextTrip].
  bool _finishingTrip = false;
  bool get finishingTrip => _finishingTrip;

  /// Whether [tripId] was already started on this phone.
  bool hasStarted(String tripId) => _startedPickups.contains(tripId);

  /// `trip:next_activated` came while the delivered trip is still being
  /// closed: [tripId] stays the next trip until then.
  Future<void> holdActivatedTrip(String tripId) async {
    if (tripId.isEmpty || tripId == _nextTripId) return;
    _nextTripId = tripId;
    _nextTripData = null;
    _nextTripStatus = null;
    await AppPreferences.setNextTripId(tripId);
    notifyListeners();
  }

  /// Forgets the next trip, leaving the trip in progress as it is.
  Future<void> _removeNextTrip(String tripId) async {
    bool same(Map<String, dynamic> data) => _idOf(data) == tripId;
    _upcomingOrders = _upcomingOrders.where((data) => !same(data)).toList();
    _activeOrders = _activeOrders.where((data) => !same(data)).toList();
    if (_activeTrip != null && same(_activeTrip!)) _activeTrip = null;
    if (_nextTripId == tripId) {
      _nextTripId = null;
      _nextTripData = null;
      _nextTripStatus = null;
      await AppPreferences.setNextTripId(null);
    }
    await AppPreferences.removeTripProgress(tripId);
    notifyListeners();
  }

  bool _isCancellingQueued = false;
  bool get isCancellingQueued => _isCancellingQueued;

  /// `POST /trips/{id}/cancel` for the queued trip: no penalty, and the
  /// current trip is untouched. Returns true once that trip is gone. On false,
  /// [errorMessage] says why; it is never retried or moved to another trip.
  Future<bool> cancelQueuedTrip(String tripId) async {
    if (_isCancellingQueued || tripId != _nextTripId) return false;
    _isCancellingQueued = true;
    _errorMessage = null;
    _lastSuspendedUntil = null;
    _lastCancelMessage = null;
    notifyListeners();
    try {
      // It may have become the current trip: cancelling then has a penalty.
      final status = await _refreshNextTripStatus();
      if (status != null && status != 'queued') {
        if (status.startsWith('cancel')) {
          await _removeNextTrip(tripId);
          return true;
        }
        _errorMessage = 'queued_cancel_unavailable';
        await loadOrders();
        return false;
      }
      _driverCancelled.add(tripId);
      final response = await _apiService.post(
        ApiEndpoints.cancelTrip(tripId),
        const <String, dynamic>{},
        requiresAuth: true,
      );
      _lastSuspendedUntil = _suspendedUntilIn(response);
      final message = _data(response)['message']?.toString().trim();
      if (message != null && message.isNotEmpty) _lastCancelMessage = message;
      await _removeNextTrip(tripId);
      await loadOrders();
      return true;
    } on ApiException catch (error) {
      _driverCancelled.remove(tripId);
      final gone =
          error.statusCode == 404 ||
          (error.statusCode == 409 &&
              error.message.toLowerCase().contains('already been cancelled'));
      if (gone) await _removeNextTrip(tripId);
      if (gone || error.statusCode == 409) await loadOrders();
      _errorMessage = error.message;
      // Already cancelled is what the driver asked for.
      return gone && error.statusCode == 409;
    } catch (_) {
      // Unknown outcome: the card stays until the server confirms.
      _driverCancelled.remove(tripId);
      _errorMessage = 'cant_reach_cancel_failed';
      return false;
    } finally {
      _isCancellingQueued = false;
      notifyListeners();
    }
  }

  /// The reserved next trip, from the freshest list that has it.
  Map<String, dynamic>? get nextTrip {
    final id = _nextTripId;
    if (id == null) return null;
    for (final data in [..._upcomingOrders, ..._activeOrders, ?_activeTrip]) {
      if (_idOf(data) == id) {
        return TripOfferData.mergeData(_nextTripData ?? const {}, data);
      }
    }
    return _nextTripData;
  }

  /// Reserves [tripId], just accepted while another trip is in progress. It
  /// shows as the Next Upcoming Trip and does not start by itself until the
  /// current trip is done.
  Future<void> reserveNextTrip(
    String tripId,
    Map<String, dynamic> offerData,
  ) async {
    if (tripId.isEmpty) return;
    _nextTripId = tripId;
    _nextTripData = {...offerData, 'tripId': tripId};
    _nextTripStatus = null;
    await AppPreferences.setNextTripId(tripId);
    notifyListeners();
    unawaited(_refreshNextTripStatus());
  }

  Future<void> _loadNextTripId() async {
    _nextTripId ??= await AppPreferences.getNextTripId();
  }

  /// The reserved trip left the lists as delivered or cancelled: it is no
  /// longer next, and the server searches for a new one.
  void _dropNextTripIfGone() {
    final id = _nextTripId;
    if (id == null) return;
    final gone = _finishedOrders.any((data) => _idOf(data) == id);
    if (!gone) return;
    _nextTripId = null;
    _nextTripData = null;
    _nextTripStatus = null;
    unawaited(AppPreferences.setNextTripId(null));
  }

  /// Starts the reserved trip: it is the live trip from here, and the
  /// customer is told the driver is on the way. Returns its data for the
  /// Direction to Pick-up screen, or null when there is none to start (or a
  /// scheduled one not yet in its start window).
  Future<Map<String, dynamic>?> startNextTrip() async {
    _finishingTrip = false;
    await _loadNextTripId();
    final data = nextTrip;
    final id = _nextTripId;
    if (data == null || id == null) return null;
    if (ScheduledStart.isWaiting(data) &&
        !ScheduledStart.isOpen(TripOfferData(data).scheduledAt)) {
      return null;
    }
    _nextTripId = null;
    _nextTripData = null;
    _nextTripStatus = null;
    _activeTrip = data;
    _startedPickups.add(id);
    await AppPreferences.setNextTripId(null);
    notifyListeners();
    try {
      await _apiService.post(ApiEndpoints.tripStatus(id), {
        'status': 'arriving',
      }, requiresAuth: true);
    } catch (error) {}
    await saveResumeStage(id, TripResumeStage.pickupDirection);
    unawaited(loadOrders());
    return data;
  }

  /// `trip:next_activated`: the server made the queued trip active. Its
  /// details are read again, then it is the live trip. Returns its data for
  /// the Direction to Pick-up screen, or null when it can't be found.
  Future<Map<String, dynamic>?> activateQueuedTrip(String? tripId) async {
    await _loadNextTripId();
    final id = (tripId != null && tripId.isNotEmpty) ? tripId : _nextTripId;
    if (id == null) return null;
    final known = _nextTripData;
    if (_nextTripId == id) {
      _nextTripId = null;
      _nextTripData = null;
      _nextTripStatus = null;
      await AppPreferences.setNextTripId(null);
    }
    await loadOrders();
    Map<String, dynamic>? data;
    for (final candidate in [?_activeTrip, ..._activeOrders]) {
      if (_idOf(candidate) == id) data = candidate;
    }
    data ??= known == null ? null : {...known, 'tripId': id};
    if (data == null) return null;
    _activeTrip = data;
    _startedPickups.add(id);
    await saveResumeStage(id, TripResumeStage.pickupDirection);
    notifyListeners();
    return data;
  }

  static String? _idOf(Map<String, dynamic> data) =>
      (data['tripId'] ?? data['id'])?.toString();

  /// Accepted scheduled jobs: loads/history?status=upcoming, and any the
  /// server already lists as active that are still waiting to start.
  List<Map<String, dynamic>> get upcomingOrders {
    final ids = _upcomingOrders.map(_idOf).toSet();
    return List.unmodifiable([
      ..._upcomingOrders,
      for (final data in [?_activeTrip, ..._activeOrders])
        if (_isWaiting(data) && ids.add(_idOf(data))) data,
      // The trip reserved behind the one in progress.
      if (_nextTripId != null && ids.add(_nextTripId)) ?nextTrip,
    ]);
  }

  /// Live jobs (loads/history?status=active), besides [activeTrip].
  List<Map<String, dynamic>> get activeOrders => List.unmodifiable(
    _activeOrders.where((data) => !_isWaiting(data) && !isNextTrip(data)),
  );

  /// Delivered or cancelled jobs (loads/history?status=history).
  List<Map<String, dynamic>> get finishedOrders =>
      List.unmodifiable(_finishedOrders);

  /// The driver's open bids on customer requests (bids/mine).
  List<DriverBid> get myBids => List.unmodifiable(_myBids);

  bool get isLoading => _isLoading;
  bool get isLoadingOrders => _isLoadingOrders;
  String? get errorMessage => _errorMessage;
  String? get ordersErrorMessage => _ordersErrorMessage;
  String? get tripId => _tripId;

  /// The active trip's id while it is still in progress (not completed or
  /// cancelled): the trip whose GPS the driver app keeps posting.
  String? get trackableTripId {
    final trip = _liveTrip;
    if (trip == null) return null;
    final id = (trip['tripId'] ?? trip['id'])?.toString();
    final status = (trip['status'] ?? trip['tripStatus'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    const finished = {
      'completed',
      'delivered',
      'cancelled',
      'canceled',
      'rejected',
      'expired',
    };
    return id == null || id.isEmpty || finished.contains(status) ? null : id;
  }

  /// The stop the driver is heading to now: the pickup until the goods are
  /// picked up, then the drop. Used for the tracking feed's `etaMinutes`.
  TripGeoPoint? get trackableDestination {
    final trip = _liveTrip;
    if (trip == null || trackableTripId == null) return null;
    final offer = TripOfferData(trip);
    final status = (trip['status'] ?? trip['tripStatus'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    const beforePickup = {
      'accepted',
      'assigned',
      'confirmed',
      'scheduled',
      'arriving_pickup',
      'arriving',
      'en_route',
      'en_route_to_pickup',
      'arrived',
      'at_pickup',
    };
    return beforePickup.contains(status) ? offer.pickupPoint : offer.dropPoint;
  }

  Map<String, dynamic>? get activeTrip {
    final trip = _liveTrip;
    return trip == null ? null : Map<String, dynamic>.unmodifiable(trip);
  }

  Map<String, dynamic> get epodResult =>
      Map<String, dynamic>.unmodifiable(_epodResult);
  Map<String, dynamic> get completionResult =>
      Map<String, dynamic>.unmodifiable(_completionResult);
  List<Map<String, dynamic>> get tripHistory =>
      List<Map<String, dynamic>>.unmodifiable(_tripHistory);
  List<XFile> get loadingProofs => List.unmodifiable(_loadingProofs);

  Future<TripResumeStage?> savedResumeStage(String tripId) async {
    final value = await AppPreferences.getTripProgress(tripId);
    for (final stage in TripResumeStage.values) {
      if (stage.storageValue == value) return stage;
    }
    return null;
  }

  Future<void> saveResumeStage(String tripId, TripResumeStage stage) async {
    final current = await savedResumeStage(tripId);
    if (current != null && current.index >= stage.index) return;
    await AppPreferences.setTripProgress(tripId, stage.storageValue);
  }

  Future<void> saveDeliveryOtp(String tripId, String otp) =>
      AppPreferences.setTripDeliveryOtp(tripId, otp);

  Future<String?> savedDeliveryOtp(String tripId) =>
      AppPreferences.getTripDeliveryOtp(tripId);

  Map<String, dynamic> dataForTrip(
    String tripId,
    Map<String, dynamic> initial,
  ) {
    final activeId = (_activeTrip?['tripId'] ?? _activeTrip?['id'])?.toString();
    return TripOfferData.mergeData(
      TripOfferData(initial).raw,
      activeId == tripId ? _activeTrip! : const {},
    );
  }

  /// Trips this driver cancelled themselves (so a cancel echoed back by the
  /// server is not reported as "the customer cancelled").
  final Set<String> _driverCancelled = {};
  bool cancelledByDriverHere(String tripId) =>
      _driverCancelled.contains(tripId);

  /// Trips the server reported as cancelled by someone else.
  final Set<String> _cancelledElsewhere = {};
  bool isCancelledElsewhere(String tripId) =>
      _cancelledElsewhere.contains(tripId);

  /// Trips whose cancellation the driver has been told about, so two trip
  /// screens in the stack don't both show it.
  final Set<String> _cancellationAnnounced = {};

  /// True for the first caller only.
  bool claimCancellationNotice(String tripId) =>
      _cancellationAnnounced.add(tripId);

  /// Fallback for a missed socket event: whether the server now reports
  /// this trip as cancelled. A cancelled trip usually stops being the active
  /// one, so then the trip itself is asked. Only an explicit `cancelled`
  /// status counts; a failed or empty answer proves nothing.
  Future<bool> isTripCancelledOnServer(String tripId) async {
    bool cancelled(Map<String, dynamic>? data) =>
        '${data?['tripStatus'] ?? data?['status'] ?? ''}'
            .trim()
            .toLowerCase()
            .startsWith('cancel');
    String? idOf(Map<String, dynamic>? data) =>
        (data?['tripId'] ?? data?['id'])?.toString();
    var found = false;
    try {
      final active = _activeTripFrom(await _activeTripResponse());
      if (idOf(active) == tripId) {
        if (!cancelled(active)) return false;
        found = true;
      }
    } catch (_) {
      // "No active trip" can be an error: ask for the trip itself.
    }
    if (!found) {
      try {
        final trip = _activeTripFrom(
          await _apiService.get(
            ApiEndpoints.tripDetails(tripId),
            requiresAuth: true,
          ),
        );
        final id = idOf(trip);
        found = (id == null || id == tripId) && cancelled(trip);
      } catch (_) {
        return false;
      }
    }
    if (found && _cancelledElsewhere.add(tripId)) notifyListeners();
    return found;
  }

  /// Fetch details without making an unrelated order-history request.
  Future<void> refreshActiveTrip(String tripId) async {
    try {
      final response = await _activeTripResponse();
      if (response is Map && response['status'] == false) {
        throw ApiException(
          statusCode: 0,
          message:
              response['message']?.toString() ?? 'Unable to load active trip',
        );
      }
      final data = _activeTripFrom(response);
      final activeId = (data?['tripId'] ?? data?['id'])?.toString();
      if (activeId == tripId) {
        _activeTrip = data;
        _tripDetailsError = null;
      }
    } catch (error) {
      _tripDetailsError = error is ApiException
          ? error.message
          : _activeTripErrorMessage(error);
    }
    notifyListeners();
  }

  /// Orders per page of loads/history.
  static const historyPageSize = 20;

  /// The last page loaded, and which lists have more, by history status.
  final Map<String, int> _historyPage = {};
  final Set<String> _historyHasMore = {};
  bool _isLoadingMoreOrders = false;
  bool _loadMoreFailed = false;

  /// Grows on every full reload, so a late next page is thrown away.
  int _ordersGeneration = 0;

  bool get isLoadingMoreOrders => _isLoadingMoreOrders;
  bool get loadMoreOrdersFailed => _loadMoreFailed;
  bool hasMoreOrders(Iterable<String> statuses) =>
      statuses.any(_historyHasMore.contains);

  /// Appends the next page of each of [statuses] (upcoming, active, history)
  /// that has one.
  Future<void> loadMoreOrders(Iterable<String> statuses) async {
    if (_isLoadingOrders || _isLoadingMoreOrders) return;
    final waiting = statuses.where(_historyHasMore.contains).toList();
    if (waiting.isEmpty) return;
    _isLoadingMoreOrders = true;
    _loadMoreFailed = false;
    notifyListeners();
    final generation = _ordersGeneration;
    final activeId = _liveTrip == null ? null : _idOf(_liveTrip!);
    for (final status in waiting) {
      try {
        final next = (_historyPage[status] ?? 1) + 1;
        final page = await _loadHistory(status, page: next);
        if (generation != _ordersGeneration) break;
        _rememberPage(status, next, page.hasMore);
        final items = page.items.where(
          (item) => activeId == null || item['tripId']?.toString() != activeId,
        );
        switch (status) {
          case 'upcoming':
            _upcomingOrders = [..._upcomingOrders, ...items];
          case 'active':
            _activeOrders = [..._activeOrders, ...items];
          default:
            _finishedOrders = [..._finishedOrders, ...items];
        }
      } catch (error) {
        _loadMoreFailed = true;
      }
    }
    _tripHistory = [..._upcomingOrders, ..._activeOrders, ..._finishedOrders];
    _isLoadingMoreOrders = false;
    notifyListeners();
  }

  void _rememberPage(String status, int page, bool hasMore) {
    _historyPage[status] = page;
    hasMore ? _historyHasMore.add(status) : _historyHasMore.remove(status);
  }

  /// The full reload under way, if any.
  Future<void>? _ordersLoad;

  /// Reloads the orders. A call made while a reload is running waits for it,
  /// so its caller never reads the lists before they have arrived.
  Future<void> loadOrders() {
    final running = _ordersLoad;
    if (running != null) return running;
    final load = _reloadOrders();
    _ordersLoad = load;
    return load.whenComplete(() {
      if (identical(_ordersLoad, load)) _ordersLoad = null;
    });
  }

  Future<void> _reloadOrders() async {
    await _loadNextTripId();
    _isLoadingOrders = true;
    _ordersErrorMessage = null;
    _loadMoreFailed = false;
    _ordersGeneration++;
    notifyListeners();

    final session = AppPreferences.sessionEnded.value;
    String? activeError;
    try {
      final response = await _activeTripResponse();
      _activeTrip = _activeTripFrom(response);
    } on ApiException catch (error) {
      if (_isNoActiveTrip(error)) {
        _activeTrip = null;
      } else {
        activeError = error.message;
      }
    } catch (error) {
      _activeTrip = null;
      activeError = _activeTripErrorMessage(error);
    }
    await _loadStartedPickups();
    // Upcoming, active and finished jobs and open bids load together; one
    // failing leaves the others.
    Future<List<Map<String, dynamic>>?> history(String status) async {
      try {
        final page = await _loadHistory(status);
        _rememberPage(status, 1, page.hasMore);
        return page.items;
      } catch (error) {
        activeError ??= error is ApiException
            ? error.message
            : 'Unable to load order history';
        return null;
      }
    }

    final results = await Future.wait([
      history('upcoming'),
      history('active'),
      history('history'),
    ]);
    // Logged out while loading: these are the old account's jobs.
    if (session != AppPreferences.sessionEnded.value) return _reset();
    _takeScheduleFrom(results[0]);
    // The live trip is listed once, not again among the history lists.
    final liveId = _liveTrip == null ? null : _idOf(_liveTrip!);
    List<Map<String, dynamic>>? others(List<Map<String, dynamic>>? items) =>
        items
            ?.where(
              (item) => liveId == null || item['tripId']?.toString() != liveId,
            )
            .toList();
    _upcomingOrders = others(results[0]) ?? _upcomingOrders;
    // DA-20: T-30 / T-10 reminders for the accepted scheduled jobs.
    if (results[0] != null) {
      unawaited(ScheduledJobReminders.schedule(upcomingOrders));
    }
    // An active row may not say it is scheduled (type, scheduledAt): its
    // Upcoming record does, so a job not yet started is not taken as live.
    final scheduled = {
      for (final row in results[0] ?? const <Map<String, dynamic>>[])
        if (_idOf(row) case final id?) id: row,
    };
    _activeOrders =
        others(results[1])
            ?.map(
              (row) => scheduled[_idOf(row)] == null
                  ? row
                  : TripOfferData.mergeData(scheduled[_idOf(row)]!, row),
            )
            .toList() ??
        _activeOrders;
    _finishedOrders = others(results[2]) ?? _finishedOrders;
    _dropNextTripIfGone();
    // A trip the server holds as queued is the next one, even if it was not
    // reserved on this phone (e.g. after reinstalling).
    if (_nextTripId == null) {
      for (final row in [?_activeTrip, ..._activeOrders, ..._upcomingOrders]) {
        if (_statusOf(row) == 'queued' && _idOf(row) != null) {
          _nextTripId = _idOf(row);
          _nextTripData = row;
          await AppPreferences.setNextTripId(_nextTripId);
          break;
        }
      }
    }
    await _refreshNextTripStatus();
    _tripHistory = [..._upcomingOrders, ..._activeOrders, ..._finishedOrders];
    try {
      _myBids = await bids.myBids();
    } catch (_) {
      // Bids are optional on this screen; jobs still show.
    }
    if (session != AppPreferences.sessionEnded.value) return _reset();
    _ordersErrorMessage = activeError;
    _isLoadingOrders = false;
    notifyListeners();
  }

  static bool _isNoActiveTrip(ApiException error) {
    final message = error.message.toLowerCase();
    return error.statusCode == 404 ||
        message.contains('no active trip') ||
        message.contains('no current trip');
  }

  /// Only what is needed to continue a job at app start: the active trip,
  /// else the active loads. Much quicker than [loadOrders].
  Future<void> loadLiveTrip() => checkLiveTrip();

  /// [loadLiveTrip], saying whether the server answered: false means a job in
  /// progress cannot be ruled out.
  Future<bool> checkLiveTrip() async {
    final session = AppPreferences.sessionEnded.value;
    var answered = true;
    try {
      _activeTrip = _activeTripFrom(await _activeTripResponse());
    } on ApiException catch (error) {
      if (_isNoActiveTrip(error)) {
        _activeTrip = null;
      } else {
        answered = false;
      }
    } catch (error) {
      answered = false;
    }
    await _loadStartedPickups();
    await _checkSchedule();
    if (_liveTrip == null) {
      try {
        _activeOrders = (await _loadHistory('active')).items;
      } catch (error) {
        answered = false;
      }
    }
    if (session != AppPreferences.sessionEnded.value) {
      _reset();
      return false;
    }
    notifyListeners();
    // A trip that was found is known, whatever else failed.
    return answered || _liveTrip != null;
  }

  Future<void> _loadStartedPickups() async {
    try {
      _startedPickups.addAll(await ScheduledJobReminders.startedTrips());
    } catch (error) {}
  }

  /// The active trip's reply may not say it was scheduled: its record in
  /// [upcoming] does.
  void _takeScheduleFrom(List<Map<String, dynamic>>? upcoming) {
    final trip = _activeTrip;
    if (trip == null || upcoming == null) return;
    for (final record in upcoming) {
      if (record['tripId']?.toString() != _idOf(trip)) continue;
      final merged = TripOfferData.mergeData(record, trip);
      if (_isWaiting(merged)) _activeTrip = merged;
      return;
    }
  }

  /// At app start: looks an unstarted active trip up in Upcoming.
  Future<void> _checkSchedule() async {
    final trip = _activeTrip;
    if (trip == null || TripOfferData(trip).scheduledAt != null) return;
    try {
      _takeScheduleFrom((await _loadHistory('upcoming')).items);
    } catch (error) {}
  }

  /// One page of loads/history for [status] (upcoming, active, history).
  Future<({List<Map<String, dynamic>> items, bool hasMore})> _loadHistory(
    String status, {
    int page = 1,
  }) async {
    final response = await _apiService.get(
      ApiEndpoints.loadsHistory(
        status: status,
        page: page,
        limit: historyPageSize,
      ),
      requiresAuth: true,
    );
    if (response is! Map || response['status'] == false) {
      throw ApiException(
        statusCode: 0,
        message: 'Unable to load order history',
      );
    }
    final data = response['data'];
    final items = data is List
        ? data
        : data is Map
        ? (data['items'] ?? data['loads'] ?? data['records'] ?? data['results'])
        : null;
    if (items is! List) {
      throw ApiException(
        statusCode: 0,
        message: 'Invalid order history response',
      );
    }
    final records = items.whereType<Map>().map((item) {
      final record = Map<String, dynamic>.from(item);
      final trip = record['trip'];
      return <String, dynamic>{
        ...record,
        'loadId': record['loadId'] ?? record['id'],
        if (trip is Map) 'tripId': record['tripId'] ?? trip['id'],
        if (trip is Map) 'tripStatus': trip['status'],
      };
    }).toList();
    // The server's page count when it sends one, else a full page means
    // there may be another.
    final meta = response['meta'] is Map && (response['meta'] as Map).isNotEmpty
        ? response['meta'] as Map
        : data is Map && data['meta'] is Map
        ? data['meta'] as Map
        : const {};
    final pages = int.tryParse(
      '${meta['pageCount'] ?? meta['totalPages'] ?? ''}',
    );
    return (
      items: records,
      hasMore:
          records.isNotEmpty &&
          (pages != null ? page < pages : items.length >= historyPageSize),
    );
  }

  /// Re-bids [bid] at [amount], then reloads the bids.
  Future<BidResult> rebid(DriverBid bid, num amount) async {
    final result = await bids.sendBid(
      TripBid(loadId: bid.loadId, amount: amount, loaderCount: 0),
    );
    if (result.sent) await reloadBids();
    return result;
  }

  /// Withdraws [bid], then reloads the bids.
  Future<BidResult> withdrawBid(DriverBid bid) async {
    final result = await bids.withdraw(bid.id, reason: 'Withdrawn by driver');
    if (result.sent) await reloadBids();
    return result;
  }

  /// Refreshes My Bids, e.g. after a bid is sent.
  Future<void> reloadBids() async {
    try {
      _myBids = await bids.myBids();
      notifyListeners();
    } catch (_) {}
  }

  Future<dynamic> _activeTripResponse() async {
    Object? firstError;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        return await _apiService.get(
          ApiEndpoints.activeTrip,
          requiresAuth: true,
        );
      } on ApiException {
        rethrow;
      } catch (error) {
        firstError ??= error;
        if (attempt == 1 || !_isTransientNetworkError(error)) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 350));
      }
    }
    throw firstError ?? StateError('Active trip request failed');
  }

  bool _isTransientNetworkError(Object error) {
    final message = error.toString().toLowerCase();
    return message.contains('failed host lookup') ||
        message.contains('socketexception') ||
        message.contains('clientexception') ||
        message.contains('connection') ||
        message.contains('timed out') ||
        message.contains('timeout');
  }

  String _activeTripErrorMessage(Object error) {
    final message = error.toString().toLowerCase();
    if (message.contains('access token not found')) {
      return 'Your session is unavailable. Please log in again.';
    }
    if (_isTransientNetworkError(error)) {
      return 'Unable to connect to Movezo. Check your internet and try again.';
    }
    return 'Unable to load the active trip. Please try again.';
  }

  Future<Map<String, dynamic>?> fetchLoadingChecklist(String tripId) async {
    try {
      final response = await _apiService.get(
        ApiEndpoints.loadingChecklist(tripId),
        requiresAuth: true,
      );
      return _responseData(response);
    } on ApiException catch (error) {
      _errorMessage = error.message;
      notifyListeners();
      return null;
    }
  }

  Future<bool> loadEpodSummary(String tripId) => _run(() async {
    final response = await _apiService.get(
      ApiEndpoints.tripEpod(tripId),
      requiresAuth: true,
    );
    final data = _responseData(response);
    if (data == null) {
      throw ApiException(statusCode: 0, message: 'Invalid ePOD response');
    }
    _epodResult = {..._epodResult, ...data};
  });

  Future<Map<String, dynamic>?> callCustomer(String tripId) async {
    try {
      final response = await _apiService.post(
        ApiEndpoints.tripCall(tripId),
        const {},
        requiresAuth: true,
      );
      if (response is! Map || response['status'] != true) {
        throw ApiException(statusCode: 0, message: 'feedback_call_failed');
      }
      return _responseData(response);
    } on ApiException catch (error) {
      _errorMessage = error.message;
      notifyListeners();
      return null;
    } catch (_) {
      _errorMessage = 'feedback_call_failed';
      notifyListeners();
      return null;
    }
  }

  /// Sends a trip OTP to be checked. A 401 about the OTP is a wrong code, not
  /// an expired login, so it must not sign the partner out mid-trip. `post`
  /// would, hence `postOptional`.
  Future<dynamic> _postOtp(String url, Map<String, dynamic> body) async {
    try {
      return await _apiService.postOptional(url, body);
    } on ApiException catch (error) {
      if (error.statusCode != 401) rethrow;
      if (error.message.toLowerCase().contains('otp')) {
        throw ApiException(
          statusCode: 400,
          message: 'Incorrect OTP, try again.',
          errorCode: error.errorCode,
        );
      }
      // Any other 401 is a real expired login.
      await AuthSessionManager.handleUnauthorized();
      rethrow;
    }
  }

  Future<bool> pickupOtp({
    required String tripId,
    required String action,
    String? otp,
  }) => _run(() async {
    await _apiService.post(ApiEndpoints.pickupOtp(tripId), {
      'action': action,
      if (otp != null && otp.isNotEmpty) 'otp': otp,
    }, requiresAuth: true);
  });

  /// Scheduled delivery (B1 step 6): on the pickup day, tells the server,
  /// and so the customer, that the partner has left for the pickup. Quiet:
  /// directions open either way.
  Future<void> startForPickup(
    String tripId,
    DateTime? pickupAt, {
    DateTime? headOut,
    DateTime? now,
  }) async {
    if (tripId.isEmpty || pickupAt == null) return;
    final current = now ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);
    // Opening directions days ahead must not tell the customer anything.
    final open = ScheduledStart.isOpen(
      pickupAt,
      headOut: headOut,
      now: current,
    );
    if (!open && !pickupAt.isBefore(today.add(const Duration(days: 1)))) {
      return;
    }
    // From here it is the live trip.
    if (open) {
      _startedPickups.add(tripId);
      notifyListeners();
    }
    try {
      await _apiService.post(ApiEndpoints.tripStatus(tripId), {
        'status': 'arriving',
      }, requiresAuth: true);
    } catch (error) {}
  }

  Future<bool> advanceStatus({
    required String tripId,
    required String status,
  }) => _run(() async {
    if (const {'in_transit', 'started'}.contains(status.trim().toLowerCase()) &&
        !await confirmPickupVerification(tripId)) {
      throw ApiException(
        statusCode: 0,
        message: 'pickup_help_start_blocked'.tr(),
      );
    }
    await _apiService.post(ApiEndpoints.tripStatus(tripId), {
      'status': status,
    }, requiresAuth: true);
    final normalized = status.trim().toLowerCase();
    if (normalized == 'arrived' || normalized == 'at_pickup') {
      await saveResumeStage(tripId, TripResumeStage.pickupOtp);
    } else if (normalized == 'in_transit' || normalized == 'started') {
      await saveResumeStage(tripId, TripResumeStage.liveTracking);
    } else if (normalized == 'reached' ||
        normalized == 'reached_destination' ||
        normalized == 'at_drop' ||
        normalized == 'arrived_at_drop') {
      // The server may not send when the driver arrived: keep it here.
      final now = DateTime.now();
      _dropArrivedAt[tripId] = now;
      await AppPreferences.setTripDropArrivedAt(tripId, now);
      await saveResumeStage(tripId, TripResumeStage.receiverVerification);
    }
  });

  /// Multi-stop trips: the stops as last read from the trip's details, and
  /// how far each got on this phone ("proof" = photo sent, not yet closed).
  final Map<String, List<TripStop>> _tripStops = {};
  final Map<String, Map<String, String>> _stopProgress = {};

  /// Trips whose stops were read from the server this session (after an app
  /// restart nothing is known until then), and those whose last read failed.
  final Set<String> _stopsLoaded = {};
  final Set<String> _stopsFailed = {};
  bool stopsLoaded(String tripId) => _stopsLoaded.contains(tripId);
  bool stopsLoadFailed(String tripId) => _stopsFailed.contains(tripId);

  /// Reads [tripId]'s stops (`GET /trips/{id}`). Failures keep what is
  /// already known.
  Future<void> loadTripStops(String tripId) async {
    _stopProgress[tripId] = await AppPreferences.getTripStopProgress(tripId);
    try {
      final data = _activeTripFrom(
        await _apiService.get(
          ApiEndpoints.tripDetails(tripId),
          requiresAuth: true,
        ),
      );
      if (data != null) {
        final stops = TripOfferData(data).deliveryStops;
        AppLog.api(
          'trip $tripId stops: '
          '${[for (final s in stops) '${s.id.isEmpty ? 'NO-ID' : s.id}:${s.status}']}'
          ' (raw keys: ${data.keys.toList()})',
        );
        if (stops.isNotEmpty) _tripStops[tripId] = stops;
        _stopsLoaded.add(tripId);
        _stopsFailed.remove(tripId);
      } else {
        _stopsFailed.add(tripId);
      }
    } catch (error) {
      AppLog.error('loadTripStops failed', error);
      _stopsFailed.add(tripId);
    }
    notifyListeners();
  }

  /// [tripId]'s stops with this phone's progress; [offer]'s when the details
  /// listed none. A stop the server reports done stays done.
  List<TripStop> stopsFor(String tripId, TripOfferData offer) {
    final progress = _stopProgress[tripId] ?? const <String, String>{};
    return [
      for (final stop in _tripStops[tripId] ?? offer.deliveryStops)
        switch (progress[stop.id]) {
          'completed' => stop.withStatus('completed'),
          'arrived' || 'proof' when !stop.isDone => stop.withStatus('arrived'),
          _ => stop,
        },
    ];
  }

  Future<void> _saveStop(String tripId, String stopId, String status) async {
    (_stopProgress[tripId] ??= {})[stopId] = status;
    await AppPreferences.setTripStopProgress(tripId, stopId, status);
    notifyListeners();
  }

  /// Whether the server already has [stopId] as [reached], after a refused
  /// call.
  Future<bool> _stopOnServer(
    String tripId,
    String stopId,
    bool Function(TripStop stop) reached,
  ) async {
    final message = _errorMessage;
    await loadTripStops(tripId);
    _errorMessage = message;
    return _tripStops[tripId]?.any((s) => s.id == stopId && reached(s)) ??
        false;
  }

  Future<bool> _stopClosedOnServer(String tripId, String stopId) =>
      _stopOnServer(tripId, stopId, (stop) => stop.isDone);

  Future<bool> arriveAtStop(String tripId, String stopId) async {
    final ok = await updateStopStatus(
      tripId: tripId,
      stopId: stopId,
      status: 'arrived',
    );
    if (!ok &&
        !await _stopOnServer(
          tripId,
          stopId,
          (stop) => stop.isArrived || stop.isDone,
        )) {
      return false;
    }
    await _saveStop(tripId, stopId, 'arrived');
    return true;
  }

  /// Closes the stop, first sending its photo when the driver added one (it
  /// is optional). A retry after the photo went through only closes it.
  Future<bool> completeStop({
    required String tripId,
    required String stopId,
    String? photoPath,
  }) async {
    if (photoPath != null && _stopProgress[tripId]?[stopId] != 'proof') {
      final sent = await submitStopEpod(
        tripId: tripId,
        stopId: stopId,
        proofType: 'photo',
        filePath: photoPath,
      );
      if (!sent) {
        if (!await _stopClosedOnServer(tripId, stopId)) return false;
        await _saveStop(tripId, stopId, 'completed');
        return true;
      }
      await _saveStop(tripId, stopId, 'proof');
    }
    final closed = await updateStopStatus(
      tripId: tripId,
      stopId: stopId,
      status: 'completed',
    );
    if (!closed && !await _stopClosedOnServer(tripId, stopId)) return false;
    await _saveStop(tripId, stopId, 'completed');
    // For the server's finish time, shown on the next stop's timeline.
    if (closed) unawaited(loadTripStops(tripId));
    return true;
  }

  Future<bool> updateStopStatus({
    required String tripId,
    required String stopId,
    required String status,
  }) => _run(() async {
    await _apiService.post(ApiEndpoints.tripStopStatus(tripId, stopId), {
      'status': status,
    }, requiresAuth: true);
  });

  Future<bool> submitStopEpod({
    required String tripId,
    required String stopId,
    required String proofType,
    required String filePath,
    String? recipientName,
    String? deliveryOtp,
  }) => _run(() async {
    final response = await _apiService.multipartPost(
      ApiEndpoints.tripStopEpod(tripId, stopId),
      requiresAuth: true,
      fields: {
        'proofType': proofType,
        if (recipientName != null && recipientName.isNotEmpty)
          'recipientName': recipientName,
        if (deliveryOtp != null && deliveryOtp.isNotEmpty)
          'deliveryOtp': deliveryOtp,
      },
      files: {'file': filePath},
    );
    _epodResult = {
      ...?_responseData(response),
      'proofType': proofType,
      if (recipientName != null && recipientName.isNotEmpty)
        'recipientName': recipientName,
      if (deliveryOtp != null && deliveryOtp.isNotEmpty)
        'deliveryOtp': deliveryOtp,
      'completedAt': DateTime.now().toUtc().toIso8601String(),
    };
  });

  /// Proof of delivery. DA-21: up to 3 delivery photos ([filePath] plus
  /// [extraFilePaths]), and for a signature order the receiver's signature
  /// instead of the delivery OTP. The API rejects unknown fields such as
  /// `verificationMethod`.
  /// TODO(backend): confirm the `signature` file field.
  Future<bool> submitTripEpod({
    required String tripId,
    String? filePath,
    required String deliveryOtp,
    required double latitude,
    required double longitude,
    required double accuracyMeters,
    required DateTime capturedAt,
    String? receiverName,
    List<String> extraFilePaths = const [],
    String? signaturePath,
  }) => _run(() async {
    final fields = {
      if (deliveryOtp.isNotEmpty) 'deliveryOtp': deliveryOtp,
      'latitude': latitude.toString(),
      'longitude': longitude.toString(),
      'accuracyMeters': accuracyMeters.toString(),
      'capturedAt': capturedAt.toUtc().toIso8601String(),
      if (receiverName != null && receiverName.isNotEmpty)
        'receiverName': receiverName,
    };
    final response =
        filePath != null && extraFilePaths.isEmpty && signaturePath == null
        ? await _apiService.multipartPost(
            ApiEndpoints.tripEpod(tripId),
            requiresAuth: true,
            fields: fields,
            files: {'files': filePath},
          )
        : await _apiService.multipartPostFiles(
            ApiEndpoints.tripEpod(tripId),
            requiresAuth: true,
            fields: fields,
            files: [
              if (filePath != null) ('files', filePath),
              for (final path in extraFilePaths) ('files', path),
              if (signaturePath != null) ('signature', signaturePath),
            ],
          );
    _checkOtpResponse(response);
    _epodResult = {
      ...?_responseData(response),
      'deliveryOtp': deliveryOtp,
      'latitude': latitude,
      'longitude': longitude,
      'accuracyMeters': accuracyMeters,
      'capturedAt': capturedAt.toUtc().toIso8601String(),
      'completedAt': capturedAt.toUtc().toIso8601String(),
      if (receiverName != null && receiverName.isNotEmpty)
        'receiverName': receiverName,
    };
  });

  Future<bool> verifyDeliveryOtp({
    required String tripId,
    required String deliveryOtp,
  }) => _run(() async {
    if (isDeliveryOtpLocked(tripId)) {
      throw ApiException(statusCode: 429, message: 'delivery_otp_locked');
    }
    Future<void> used([int? serverLeft]) async {
      final left =
          serverLeft ?? (deliveryOtpAttemptsLeft(tripId) - 1).clamp(0, 99);
      _deliveryOtpAttemptsLeft[tripId] = left;
      await AppPreferences.setTripOtpAttempts(tripId, 'delivery', left);
    }

    final dynamic response;
    try {
      response = await _postOtp(ApiEndpoints.tripEpodOtp(tripId), {
        'deliveryOtp': deliveryOtp,
      });
    } on ApiException catch (error) {
      if (_lockCodes.contains(error.errorCode) || error.statusCode == 429) {
        await used(0);
        throw ApiException(statusCode: 429, message: 'delivery_otp_locked');
      }
      if (const {400, 409, 422}.contains(error.statusCode)) await used();
      rethrow;
    }
    if (response is Map && response['status'] == false) await used();
    _checkOtpResponse(response);
    _deliveryOtpAttemptsLeft.remove(tripId);
    await AppPreferences.setTripOtpAttempts(tripId, 'delivery', null);
  });

  Future<bool> completeTrip(String tripId) => _run(() async {
    // Before the request: the server may start the next trip straight away.
    _finishingTrip = true;
    final dynamic response;
    try {
      response = await _apiService.post(
        ApiEndpoints.completeTrip(tripId),
        const {},
        requiresAuth: true,
      );
    } catch (_) {
      _finishingTrip = false;
      rethrow;
    }
    _completionResult = {
      ...await _tripTimes(tripId),
      ...?_responseData(response),
    };
    await saveResumeStage(tripId, TripResumeStage.completed);
    await AppPreferences.removeTripDeliveryOtp(tripId);
    _detention.remove(tripId);
    await AppPreferences.removeTripDetention(tripId);
    await loadOrders();
  });

  /// When the trip was accepted, started and completed, for the earnings and
  /// payment screens; empty when the trip can't be read.
  Future<Map<String, dynamic>> _tripTimes(String tripId) async {
    try {
      final trip = _activeTripFrom(
        await _apiService.get(
          ApiEndpoints.tripDetails(tripId),
          requiresAuth: true,
        ),
      );
      return {
        for (final key in const [
          'acceptedAt',
          'assignedAt',
          'startedAt',
          'completedAt',
          'durationMinutes',
        ])
          if (trip?[key] != null) key: trip![key],
      };
    } catch (_) {
      return const {};
    }
  }

  /// Suspension end the server sent with the last driver cancellation
  /// (`data.rideSuspendedUntil`), if any.
  DateTime? _lastSuspendedUntil;
  DateTime? get lastSuspendedUntil => _lastSuspendedUntil;

  /// The server's message for the last driver cancellation (shown as is).
  String? _lastCancelMessage;
  String? get lastCancelMessage => _lastCancelMessage;

  /// DA-22: the partner cancels a job they accepted, via the bodyless
  /// `POST /trips/{id}/cancel` (no reason is asked or sent). Allowed while
  /// assigned / arriving_pickup, or at_pickup before the pickup OTP. The
  /// backend suspends the driver for 1 hour. On 404 (not this driver's) or
  /// 409 (no longer eligible) the trip state is refreshed; no retry.
  Future<bool> cancelByDriver(String tripId) async {
    _driverCancelled.add(tripId);
    _lastSuspendedUntil = null;
    _lastCancelMessage = null;
    int? failedStatus;
    final ok = await _run(() async {
      final dynamic response;
      try {
        response = await _apiService.post(
          ApiEndpoints.cancelTrip(tripId),
          const <String, dynamic>{},
          requiresAuth: true,
        );
      } on ApiException catch (error) {
        failedStatus = error.statusCode;
        rethrow;
      }
      _lastSuspendedUntil = _suspendedUntilIn(response);
      final data = response is Map && response['data'] is Map
          ? response['data'] as Map
          : const {};
      final message = data['message']?.toString().trim();
      if (message != null && message.isNotEmpty) _lastCancelMessage = message;
      await AppPreferences.removeTripProgress(tripId);
      await AppPreferences.removeTripDeliveryOtp(tripId);
      await AppPreferences.removeTripDetention(tripId);
      await loadOrders();
    });
    if (!ok && (failedStatus == 404 || failedStatus == 409)) {
      final message = _errorMessage;
      await loadOrders();
      _errorMessage = message;
      notifyListeners();
    }
    return ok;
  }

  Future<bool> updateDetention({
    required String tripId,
    required String action,
    String? reason,
  }) => _run(() async {
    await _apiService.post(ApiEndpoints.tripDetention(tripId), {
      'action': action,
      if (reason != null && reason.isNotEmpty) 'reason': reason,
    }, requiresAuth: true);
  });

  // --- Waiting (detention) clock: driver-trip-waiting-time-frontend.html ---

  final Map<String, TripDetention> _detention = {};
  final Set<String> _detentionBusy = {};

  /// The trip's last saved waiting clock (null before the first start).
  TripDetention? detention(String tripId) => _detention[tripId];

  /// A start/stop request is in flight: disable the button.
  bool isDetentionBusy(String tripId) => _detentionBusy.contains(tripId);

  /// Restores the saved record. The API has no read route, so the local copy
  /// is the only way to show an active timer after reopening.
  Future<void> loadDetention(String tripId) async {
    if (_detention.containsKey(tripId)) return;
    final saved = await AppPreferences.getTripDetention(tripId);
    if (saved == null) return;
    _detention[tripId] = TripDetention.fromJson(tripId, saved);
    notifyListeners();
  }

  /// Starts the waiting clock. Returns null on success, else the message to
  /// show. The visible timer only starts from the server's `startedAt`.
  Future<String?> startDetention(String tripId, {String? reason}) =>
      _detentionAction(tripId, 'start', reason: reason);

  /// Stops the waiting clock and keeps the server's recorded duration.
  Future<String?> stopDetention(String tripId) =>
      _detentionAction(tripId, 'stop');

  Future<String?> _detentionAction(
    String tripId,
    String action, {
    String? reason,
  }) async {
    if (_detentionBusy.contains(tripId)) return null;
    _detentionBusy.add(tripId);
    notifyListeners();
    try {
      final trimmed = reason?.trim() ?? '';
      final response = await _apiService.post(
        ApiEndpoints.tripDetention(tripId),
        {
          'action': action,
          // Optional; the server accepts 2-250 characters.
          if (trimmed.length >= 2)
            'reason': trimmed.length > 250
                ? trimmed.substring(0, 250)
                : trimmed,
        },
        requiresAuth: true,
      );
      final data = _responseData(response);
      if (data == null) {
        throw ApiException(
          statusCode: 0,
          message: 'Waiting timer response was empty. Please try again.',
        );
      }
      await _saveDetention(TripDetention.fromJson(tripId, data));
      return null;
    } on ApiException catch (error) {
      // 409 on start: a clock is already running. Keep it active (no
      // duplicate); the start time is unknown if the local copy was lost.
      if (action == 'start' && error.statusCode == 409) {
        final current = _detention[tripId];
        if (current == null || !current.isActive) {
          await _saveDetention(
            TripDetention(tripId: tripId, status: 'active', reason: reason),
          );
        }
        return null;
      }
      // 404 on stop: no active clock server-side. Do not silently mark it
      // stopped; drop a stale local "active" so the driver can start again.
      if (action == 'stop' && error.statusCode == 404) {
        final current = _detention[tripId];
        if (current != null && current.isActive) {
          _detention.remove(tripId);
          await AppPreferences.removeTripDetention(tripId);
        }
      }
      final message = error.message.trim();
      return message.isEmpty ? 'Unable to update waiting timer' : message;
    } catch (_) {
      return 'Unable to update waiting timer. Please try again.';
    } finally {
      _detentionBusy.remove(tripId);
      notifyListeners();
    }
  }

  Future<void> _saveDetention(TripDetention value) async {
    _detention[value.tripId] = value;
    await AppPreferences.setTripDetention(value.tripId, value.toJson());
  }

  /// Set when the last [acceptLoad] failed because the request was already
  /// gone (taken, expired or cancelled); null otherwise.
  RequestClosedKind? _acceptClosedKind;
  RequestClosedKind? get acceptClosedKind => _acceptClosedKind;

  /// What the last accept reply said the booking is: true for scheduled,
  /// false for instant/ftl, null when the reply names no type.
  bool? _acceptedScheduled;

  /// The last accept answered `queued: true` / `status: "queued"`: the trip
  /// waits behind the current one and must not start.
  bool _acceptedQueued = false;
  bool get acceptedQueued => _acceptedQueued;
  bool? get acceptedScheduled => _acceptedScheduled;

  /// Whether another scheduled job may be accepted: a completed or
  /// cancelled one has left [upcomingOrders], which frees its slot.
  bool get canAcceptScheduled =>
      !ScheduledJobLimit.isReached(upcomingOrders.length);

  Future<bool> acceptLoad({
    required String loadId,
    required String vehicleId,
    bool scheduled = false,
  }) async {
    _acceptClosedKind = null;
    _acceptedScheduled = null;
    _acceptedQueued = false;
    if (scheduled && !canAcceptScheduled) {
      _errorMessage = ScheduledJobLimit.message();
      notifyListeners();
      return false;
    }
    return _run(() async {
      final dynamic response;
      try {
        response = await _apiService.post(ApiEndpoints.acceptLoad(loadId), {
          'vehicleId': int.tryParse(vehicleId) ?? vehicleId,
        }, requiresAuth: true);
      } on ApiException catch (error) {
        if (ScheduledJobLimit.isLimitError(
          errorCode: error.errorCode,
          message: error.message,
        )) {
          // The server's count is the one that counts.
          throw ApiException(
            statusCode: error.statusCode,
            message: ScheduledJobLimit.message(),
          );
        }
        _acceptClosedKind = RequestClosedKind.fromApiError(
          statusCode: error.statusCode,
          errorCode: error.errorCode,
          message: error.message,
        );
        rethrow;
      }
      final data = _data(response);
      _tripId = data['tripId']?.toString();
      if (_tripId == null || _tripId!.isEmpty) {
        throw ApiException(statusCode: 0, message: 'Trip ID is missing');
      }
      // The reply's own type decides; it also carries scheduledAt.
      final reply = TripOfferData(data);
      final type = data['type']?.toString().trim();
      if (type != null && type.isNotEmpty && type != 'standalone') {
        _acceptedScheduled = reply.isScheduled;
      }
      _acceptedQueued =
          data['queued'] == true ||
          data['status']?.toString().toLowerCase() == 'queued';
      // A scheduled or queued job waits: nothing to resume into.
      if (_acceptedScheduled != true && !_acceptedQueued) {
        await saveResumeStage(_tripId!, TripResumeStage.pickupDirection);
      }
    });
  }

  Future<bool> markArrived(String tripId) => _run(() async {
    await _apiService.post(ApiEndpoints.tripStatus(tripId), {
      'status': 'arrived',
    }, requiresAuth: true);
    // Waiting time at the pickup starts now.
    final now = DateTime.now();
    _pickupArrivedAt[tripId] = now;
    await AppPreferences.setTripPickupArrivedAt(tripId, now);
    await saveResumeStage(tripId, TripResumeStage.pickupOtp);
  });

  final Map<String, DateTime> _pickupArrivedAt = {};
  final Map<String, DateTime> _dropArrivedAt = {};

  /// When the driver marked arrival at [tripId]'s drop (this session, or
  /// after [loadDropArrivedAt]).
  DateTime? dropArrivedAt(String tripId) => _dropArrivedAt[tripId];

  /// Reads the saved drop arrival time (e.g. after the app was reopened).
  Future<void> loadDropArrivedAt(String tripId) async {
    if (_dropArrivedAt.containsKey(tripId)) return;
    final saved = await AppPreferences.getTripDropArrivedAt(tripId);
    if (saved == null) return;
    _dropArrivedAt[tripId] = saved;
    notifyListeners();
  }

  /// When the driver marked arrival at [tripId]'s pickup (this session, or
  /// after [loadPickupArrivedAt]).
  DateTime? pickupArrivedAt(String tripId) => _pickupArrivedAt[tripId];

  /// Reads the saved arrival time (e.g. after the app was reopened).
  Future<void> loadPickupArrivedAt(String tripId) async {
    if (_pickupArrivedAt.containsKey(tripId)) return;
    final saved = await AppPreferences.getTripPickupArrivedAt(tripId);
    if (saved == null) return;
    _pickupArrivedAt[tripId] = saved;
    notifyListeners();
  }

  /// DA-17: wrong pickup OTP attempts allowed before the OTP locks, unless
  /// the server says how many are left.
  static const pickupOtpMaxAttempts = 3;
  final Map<String, int> _pickupOtpAttemptsLeft = {};

  /// Attempts left for the trip's pickup OTP (resets on a resend).
  int pickupOtpAttemptsLeft(String tripId) =>
      _pickupOtpAttemptsLeft[tripId] ?? pickupOtpMaxAttempts;

  bool isPickupOtpLocked(String tripId) => pickupOtpAttemptsLeft(tripId) <= 0;

  /// The last verify failed because the OTP was wrong (not a network error).
  bool _pickupOtpWrong = false;
  bool get pickupOtpWrong => _pickupOtpWrong;

  static const _lockCodes = {
    'OTP_LOCKED',
    'TOO_MANY_ATTEMPTS',
    'MAX_ATTEMPTS_EXCEEDED',
    'OTP_ATTEMPTS_EXCEEDED',
  };

  /// Attempts left as the server reports them, if it does.
  static int? _attemptsLeftIn(dynamic body) {
    if (body is! Map) return null;
    for (final source in [body, body['data'], body['error'], body['details']]) {
      if (source is! Map) continue;
      for (final key in const [
        'attemptsLeft',
        'attemptsRemaining',
        'remainingAttempts',
      ]) {
        final value = int.tryParse('${source[key] ?? ''}');
        if (value != null) return value;
      }
    }
    return null;
  }

  Future<bool> verifyPickupOtp({required String tripId, required String otp}) {
    _pickupOtpWrong = false;
    return _run(() async {
      if (isPickupOtpLocked(tripId)) {
        throw ApiException(statusCode: 0, message: 'pickup_otp_locked');
      }
      if (!RegExp(r'^\d{5}$').hasMatch(otp)) {
        throw ApiException(
          statusCode: 0,
          message: 'Enter the complete 5 digit OTP',
        );
      }
      dynamic response;
      try {
        response = await _postOtp(ApiEndpoints.pickupOtpV2(tripId), {
          'action': 'verify',
          'otp': otp,
        });
      } on ApiException catch (error) {
        if (_lockCodes.contains(error.errorCode) || error.statusCode == 429) {
          _pickupOtpAttemptsLeft[tripId] = 0;
          unawaited(AppPreferences.setTripOtpAttempts(tripId, 'pickup', 0));
          throw ApiException(statusCode: 429, message: 'pickup_otp_locked');
        }
        // A rejected OTP; network, auth and server errors don't use up an
        // attempt.
        if (const {400, 409, 422}.contains(error.statusCode)) {
          // Refused because the customer cancelled: not a wrong OTP.
          if (await isTripCancelledOnServer(tripId)) {
            throw ApiException(
              statusCode: error.statusCode,
              message: 'The customer cancelled this trip.',
            );
          }
          _wrongPickupOtp(tripId, null);
        }
        rethrow;
      }
      if (response is! Map || response['status'] != true) {
        // Only an explicit rejection uses up an attempt, not a malformed
        // response.
        if (response is Map && response['status'] == false) {
          _wrongPickupOtp(tripId, _attemptsLeftIn(response));
        }
        throw ApiException(statusCode: 0, message: 'OTP verification failed');
      }
      _pickupOtpAttemptsLeft.remove(tripId);
      await AppPreferences.setTripOtpAttempts(tripId, 'pickup', null);
      await saveResumeStage(tripId, TripResumeStage.loadingChecklist);
    });
  }

  void _wrongPickupOtp(String tripId, int? serverLeft) {
    _pickupOtpWrong = true;
    final left = serverLeft ?? (pickupOtpAttemptsLeft(tripId) - 1).clamp(0, 99);
    _pickupOtpAttemptsLeft[tripId] = left;
    unawaited(AppPreferences.setTripOtpAttempts(tripId, 'pickup', left));
  }

  /// Restores the attempts used before the app was closed, so a restart
  /// cannot unlock a locked OTP. The server enforces the limit as well.
  Future<void> loadOtpAttempts(String tripId) async {
    final pickup = await AppPreferences.getTripOtpAttempts(tripId, 'pickup');
    final delivery = await AppPreferences.getTripOtpAttempts(
      tripId,
      'delivery',
    );
    if (pickup != null) {
      final current = _pickupOtpAttemptsLeft[tripId];
      _pickupOtpAttemptsLeft[tripId] = current == null || pickup < current
          ? pickup
          : current;
    }
    if (delivery != null) _deliveryOtpAttemptsLeft[tripId] = delivery;
    notifyListeners();
  }

  /// Delivery OTP: the same 3-attempt limit as the pickup OTP.
  final Map<String, int> _deliveryOtpAttemptsLeft = {};
  int deliveryOtpAttemptsLeft(String tripId) =>
      _deliveryOtpAttemptsLeft[tripId] ?? pickupOtpMaxAttempts;
  bool isDeliveryOtpLocked(String tripId) =>
      deliveryOtpAttemptsLeft(tripId) <= 0;

  /// Fresh server state, not a saved resume stage or a client-supplied offer.
  /// Support must publish an authoritative verification result before this opens.
  Future<bool> confirmPickupVerification(String tripId) async {
    try {
      final response = await _activeTripResponse();
      if (response is! Map || response['status'] != true) return false;
      final data = _activeTripFrom(response);
      if ((data?['tripId'] ?? data?['id'])?.toString() != tripId) return false;
      _activeTrip = data;
      final otp = data?['pickupOtp'];
      return otp is Map && otp['verified'] == true;
    } catch (_) {
      return false;
    } finally {
      notifyListeners();
    }
  }

  Future<bool> resendDeliveryOtp(String tripId) => _run(() async {
    _deliveryOtpResendResult = {};
    final response = await _apiService.post(
      ApiEndpoints.deliveryOtpResend(tripId),
      {},
      requiresAuth: true,
    );
    _checkOtpResponse(response);
    _deliveryOtpResendResult = response is Map
        ? Map<String, dynamic>.from(response)
        : {};
    // A new OTP from the server: a fresh set of attempts.
    _deliveryOtpAttemptsLeft.remove(tripId);
    await AppPreferences.setTripOtpAttempts(tripId, 'delivery', null);
  });

  void _checkOtpResponse(dynamic response) {
    if (response is Map && response['status'] == false) {
      throw ApiException(
        statusCode: int.tryParse('${response['statusCode']}') ?? 0,
        message: response['message']?.toString() ?? 'OTP verification failed',
      );
    }
  }

  Future<bool> resendPickupOtp(String tripId) => _run(() async {
    final response = await _apiService.post(
      ApiEndpoints.pickupOtpResend(tripId),
      const {},
      requiresAuth: true,
    );
    if (response is! Map || response['status'] != true) {
      throw ApiException(
        statusCode: 0,
        message: 'Unable to resend OTP. Try again.',
      );
    }
    // A new OTP: a fresh set of attempts.
    _pickupOtpAttemptsLeft.remove(tripId);
    await AppPreferences.setTripOtpAttempts(tripId, 'pickup', null);
    _pickupOtpWrong = false;
  });

  Future<bool> addLoadingProof(XFile image) async {
    _errorMessage = null;
    if (_loadingProofs.length >= 4) {
      _errorMessage = 'You can upload a maximum of 4 photos';
      notifyListeners();
      return false;
    }
    final extension = image.path.split('.').last.toLowerCase();
    if (!{'jpg', 'jpeg', 'png'}.contains(extension)) {
      _errorMessage = 'Please select a JPG, JPEG, or PNG image';
      notifyListeners();
      return false;
    }
    if (await image.length() > maximumImageBytes) {
      _errorMessage = 'Each image must be 500KB or smaller';
      notifyListeners();
      return false;
    }
    _loadingProofs.add(image);
    notifyListeners();
    return true;
  }

  void removeLoadingProof(int index) {
    if (index < 0 || index >= _loadingProofs.length) return;
    _loadingProofs.removeAt(index);
    notifyListeners();
  }

  void clearFlowData() {
    _loadingProofs.clear();
    _tripId = null;
    _epodResult = {};
    _completionResult = {};
    _errorMessage = null;
    _isLoading = false;
    notifyListeners();
  }

  Future<bool> submitChecklistAndStart({
    required String tripId,
    required bool itemsLoaded,
    required bool fragileItemsSecured,
    required bool packagingComplete,
    required bool crewReady,
    bool skipped = false,
  }) async {
    // Every checklist item and the loading photos are optional; the driver
    // may also skip the checklist entirely (no photos are uploaded then).
    if (!skipped && _loadingProofs.length > 4) {
      _errorMessage = 'Upload up to 4 loading photos';
      notifyListeners();
      return false;
    }
    return _run(() async {
      if (!await confirmPickupVerification(tripId)) {
        throw ApiException(
          statusCode: 0,
          message: 'pickup_help_start_blocked'.tr(),
        );
      }
      final checklistResponse = await _apiService.multipartPut(
        ApiEndpoints.loadingChecklist(tripId),
        requiresAuth: true,
        fields: {
          'itemsLoaded': itemsLoaded.toString(),
          'fragileItemsSecured': fragileItemsSecured.toString(),
          'packagingComplete': packagingComplete.toString(),
          'crewReady': crewReady.toString(),
        },
        files: {
          'files': skipped
              ? const <String>[]
              : _loadingProofs.map((image) => image.path).toList(),
        },
      );
      if (checklistResponse is! Map || checklistResponse['status'] != true) {
        throw ApiException(
          statusCode: 0,
          message: 'Unable to complete this action',
        );
      }
      final startResponse = await _apiService.post(
        ApiEndpoints.startTrip(tripId),
        const {},
        requiresAuth: true,
      );
      if (startResponse is! Map || startResponse['status'] != true) {
        throw ApiException(
          statusCode: 0,
          message: 'Unable to complete this action',
        );
      }
      await saveResumeStage(tripId, TripResumeStage.liveTracking);
    });
  }

  Future<bool> _run(Future<void> Function() action) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await action();
      return true;
    } on ApiException catch (error) {
      _errorMessage = error.message;
      return false;
    } catch (_) {
      _errorMessage = 'Unable to complete this action';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  static DateTime? _suspendedUntilIn(dynamic response) {
    if (response is! Map) return null;
    for (final source in [response, response['data']]) {
      if (source is! Map) continue;
      for (final key in const [
        'rideSuspendedUntil',
        'suspendedUntil',
        'suspensionEndsAt',
        'blockedUntil',
      ]) {
        final value = source[key];
        if (value == null) continue;
        final parsed = DateTime.tryParse(value.toString());
        if (parsed != null) return parsed.toLocal();
      }
    }
    return null;
  }

  Map<String, dynamic> _data(dynamic response) {
    if (response is Map && response['data'] is Map) {
      return Map<String, dynamic>.from(response['data'] as Map);
    }
    throw ApiException(statusCode: 0, message: 'Invalid server response');
  }

  Map<String, dynamic>? _responseData(dynamic response) {
    if (response is! Map) return null;
    final data = response['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    return null;
  }

  Map<String, dynamic>? _activeTripFrom(dynamic response) {
    final data = _responseData(response);
    if (data == null || data.isEmpty) return null;
    final nestedTrip = data['trip'];
    if (nestedTrip is Map) {
      return {...data, ...Map<String, dynamic>.from(nestedTrip)};
    }
    return data;
  }
}
