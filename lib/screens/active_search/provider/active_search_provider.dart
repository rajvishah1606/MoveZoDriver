import 'package:movezodriver/core/services/scheduled_job_limit.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../models/active_search_job.dart';

/// Active Job Search: the nearby jobs the driver can accept, refreshed every
/// 15 seconds while the screen is open.
class ActiveSearchProvider extends ChangeNotifier {
  ActiveSearchProvider({
    ApiService? apiService,
    Future<Position?> Function()? locate,
  }) : _api = apiService ?? ApiService(),
       _locate = locate ?? _currentPosition;

  final ApiService _api;
  final Future<Position?> Function() _locate;

  static const refreshEvery = Duration(seconds: 15);

  /// Search radius choices, in km.
  static const radii = [5, 10, 25, 50];

  List<ActiveSearchJob> _jobs = const [];
  bool _loading = false;
  bool _loaded = false;
  String? _error;
  DateTime? _updatedAt;
  int _radiusKm = 10;
  String? _acceptingKey;
  Timer? _timer;
  bool _disposed = false;

  /// The jobs still open: an instant request leaves the list at the server's
  /// deadline.
  List<ActiveSearchJob> get jobs => List.unmodifiable(
    _jobs.where((job) => !_hasExpired(job) && !_declined.contains(job.key)),
  );

  final Set<String> _declined = {};

  /// Decline Job: hidden while this screen is open. Nothing is sent.
  void decline(ActiveSearchJob job) {
    _declined.add(job.key);
    notifyListeners();
  }

  static bool _hasExpired(ActiveSearchJob job) =>
      !job.isFutureJob &&
      job.deadline != null &&
      !job.deadline!.isAfter(DateTime.now());

  Timer? _expiryTimer;

  /// Redraws the list when the next instant request expires.
  void _watchExpiry() {
    _expiryTimer?.cancel();
    final now = DateTime.now();
    DateTime? next;
    for (final job in _jobs) {
      final at = job.deadline;
      if (job.isFutureJob || at == null || !at.isAfter(now)) continue;
      if (next == null || at.isBefore(next)) next = at;
    }
    if (next == null) return;
    _expiryTimer = Timer(next.difference(now), () {
      if (_disposed) return;
      notifyListeners();
      _watchExpiry();
    });
  }

  bool get isLoading => _loading;

  /// A first load finished (with jobs, none, or an error).
  bool get loaded => _loaded;
  String? get error => _error;
  DateTime? get updatedAt => _updatedAt;
  int get radiusKm => _radiusKm;
  bool isAccepting(ActiveSearchJob job) => _acceptingKey == job.key;

  /// Any accept is being sent: the other jobs wait.
  bool get isBusy => _acceptingKey != null;

  /// The trip the last accept started, when the server's reply names it.
  String? _acceptedTripId;
  String? get acceptedTripId => _acceptedTripId;

  /// End of the ride suspension after a driver cancellation, from the last
  /// feed response (`meta.suspension`); null when the server sent none.
  /// The server decides eligibility: this only drives the countdown.
  DateTime? _suspendedUntil;
  DateTime? get suspendedUntil => _suspendedUntil;
  bool get isSuspended => _suspendedUntil != null;

  /// Time left for display, counted down locally from the server's
  /// `remainingSeconds` (never below zero).
  Duration get suspensionRemaining {
    final until = _suspendedUntil;
    if (until == null) return Duration.zero;
    final left = until.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  /// `meta.suspension` of a feed response: `remainingSeconds` from now,
  /// else `rideSuspendedUntil`; null when absent (not suspended).
  static DateTime? suspensionEndIn(dynamic response) {
    if (response is! Map || response['meta'] is! Map) return null;
    final suspension = (response['meta'] as Map)['suspension'];
    if (suspension is! Map) return null;
    final seconds = num.tryParse('${suspension['remainingSeconds']}');
    if (seconds != null) {
      return seconds <= 0
          ? null
          : DateTime.now().add(Duration(seconds: seconds.ceil()));
    }
    final until = DateTime.tryParse('${suspension['rideSuspendedUntil']}');
    return until != null && until.isAfter(DateTime.now())
        ? until.toLocal()
        : null;
  }

  /// The driver's position, or null (the feed then uses the last known
  /// driver location on the server).
  static Future<Position?> _currentPosition() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      return await Geolocator.getLastKnownPosition() ??
          await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              timeLimit: Duration(seconds: 8),
            ),
          );
    } catch (_) {
      return null;
    }
  }

  /// Loads now and every [refreshEvery] until [stop].
  void start() {
    load();
    _timer?.cancel();
    _timer = Timer.periodic(refreshEvery, (_) => load(quiet: true));
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _expiryTimer?.cancel();
  }

  /// DA-01: the radius follows the driver's vehicle class.
  bool _autoRadius = false;
  bool get isAutoRadius => _autoRadius;

  /// Sets the vehicle-class radius (no-op when unchanged).
  void applyAutoRadius(int km) {
    _autoRadius = true;
    setRadius(km);
  }

  void setRadius(int km) {
    if (km == _radiusKm) return;
    _radiusKm = km;
    notifyListeners();
    load();
  }

  /// GET /loads/active-search. [quiet] refreshes keep the list on screen
  /// and don't replace it with an error.
  Future<void> load({bool quiet = false}) async {
    if (_loading || _disposed) return;
    _loading = true;
    if (!quiet) _error = null;
    notifyListeners();
    try {
      final position = await _locate();
      final uri = Uri.parse(ApiEndpoints.activeJobSearch).replace(
        queryParameters: {
          if (position != null) ...{
            'lat': position.latitude.toStringAsFixed(6),
            'lng': position.longitude.toStringAsFixed(6),
          },
          'radiusKm': '$_radiusKm',
        },
      );
      final response = await _api.get(uri.toString(), requiresAuth: true);
      if (response is Map && response['status'] == false) {
        throw ApiException(
          statusCode: 0,
          message: response['message']?.toString() ?? '',
        );
      }
      _jobs = ActiveSearchJob.listFrom(response).map(_withDistance).toList();
      unawaited(_loadDistances());
      _watchExpiry();
      _suspendedUntil = suspensionEndIn(response);
      _error = null;
      _updatedAt = DateTime.now();
    } on ApiException catch (error) {
      if (!quiet || _jobs.isEmpty) {
        _error = error.message.isEmpty ? 'active_search_failed' : error.message;
      }
    } catch (_) {
      if (!quiet || _jobs.isEmpty) _error = 'active_search_failed';
    } finally {
      _loading = false;
      _loaded = true;
      if (!_disposed) notifyListeners();
    }
  }

  /// The list rows carry no trip distance; each delivery's offer details do.
  /// Kept by job key, so a job is asked about only once (null: not known).
  final Map<String, num?> _tripKm = {};
  bool _loadingDistances = false;

  ActiveSearchJob _withDistance(ActiveSearchJob job) {
    final km = _tripKm[job.key];
    if (km == null || job.tripDistanceKm != null) return job;
    return ActiveSearchJob.fromJson({...job.raw, 'tripDistanceKm': km});
  }

  /// Fills in the distance from GET /loads/{id}/offer. A job whose offer
  /// can't be read stays as it is.
  Future<void> _loadDistances() async {
    if (_loadingDistances) return;
    _loadingDistances = true;
    try {
      for (final job in _jobs.toList()) {
        if (_disposed) return;
        if (job.isShifting ||
            job.id.isEmpty ||
            job.tripDistanceKm != null ||
            _tripKm.containsKey(job.key)) {
          continue;
        }
        try {
          final response = await _api.getOptional(
            ApiEndpoints.loadOffer(Uri.encodeComponent(job.id)),
          );
          final data = response is Map ? response['data'] : null;
          final route = data is Map ? data['route'] : null;
          _tripKm[job.key] = route is Map
              ? num.tryParse('${route['tripDistanceKm']}')
              : null;
        } on ApiException catch (error) {
          // Not offered to this driver, or gone: don't ask again.
          if (error.statusCode >= 400 && error.statusCode < 500) {
            _tripKm[job.key] = null;
          }
        } catch (_) {
          // Tried again on the next refresh.
        }
        if (_disposed) return;
        _jobs = _jobs.map(_withDistance).toList();
        notifyListeners();
      }
    } finally {
      _loadingDistances = false;
    }
  }

  /// Accepts [job] with [vehicleId]: a delivery by load id, office or home
  /// shifting by request id. Returns null on success, else a translation
  /// key or the server's message. The list is refreshed either way.
  Future<String?> accept(ActiveSearchJob job, String vehicleId) async {
    if (_acceptingKey != null) return null;
    // Never sent once the request has expired.
    if (_hasExpired(job)) {
      notifyListeners();
      return 'active_search_offer_expired';
    }
    _acceptingKey = job.key;
    _acceptedTripId = null;
    notifyListeners();
    try {
      final url = switch (job.kind) {
        ActiveJobKind.officeShifting => ApiEndpoints.acceptOfficeShifting(
          job.acceptId,
        ),
        ActiveJobKind.homeShifting => ApiEndpoints.acceptHomeShifting(
          job.acceptId,
        ),
        _ => ApiEndpoints.acceptLoad(Uri.encodeComponent(job.acceptId)),
      };
      final response = await _api.post(url, {
        'vehicleId': int.tryParse(vehicleId) ?? vehicleId,
      }, requiresAuth: true);
      if (response is Map && response['status'] == false) {
        final message = response['message']?.toString() ?? '';
        return message.isEmpty ? 'active_search_accept_failed' : message;
      }
      final data = response is Map ? response['data'] : null;
      final tripId = data is Map ? data['tripId']?.toString() : null;
      _acceptedTripId = tripId == null || tripId.isEmpty ? null : tripId;
      // Taken: gone from the list straight away.
      _jobs = _jobs.where((item) => item.key != job.key).toList();
      return null;
    } on ApiException catch (error) {
      if (ScheduledJobLimit.isLimitError(
        errorCode: error.errorCode,
        message: error.message,
      )) {
        return ScheduledJobLimit.message();
      }
      return error.message.isEmpty
          ? 'active_search_accept_failed'
          : error.message;
    } catch (_) {
      return 'active_search_accept_failed';
    } finally {
      _acceptingKey = null;
      if (!_disposed) {
        notifyListeners();
        unawaited(load(quiet: true));
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    super.dispose();
  }
}
