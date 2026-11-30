import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../trip_module/models/trip_offer_data.dart';
import '../models/shifting_driver_data.dart';

class ShiftingDriverProvider extends ChangeNotifier {
  ShiftingDriverProvider({
    required ApiService apiService,
    required Stream<Map<String, dynamic>> events,
  }) : _api = apiService {
    _subscription = events.listen(handleEvent);
  }
  final ApiService _api;
  late final StreamSubscription<Map<String, dynamic>> _subscription;
  Timer? _timer;
  final Map<String, ShiftingDriverData> _offers = {};
  final Map<String, ShiftingDriverData> _jobs = {};
  final Set<String> _dismissed = {};
  final Set<String> _unavailable = {};
  int _generation = 0;
  int _revision = 0;
  bool _disposed = false;
  bool isRefreshing = false;
  bool isSubmitting = false;
  String? errorMessage;
  final Map<bool, String> _recoveryErrors = {};
  String? _actionError;
  bool? _actionHome;
  String? errorFor(bool home) => _actionHome == home && _actionError != null
      ? _actionError
      : _recoveryErrors[home];
  List<ShiftingDriverData> get offers =>
      _offers.values.where((item) => !item.expired && !item.terminal).toList();
  List<ShiftingDriverData> get jobs =>
      _jobs.values.where((item) => !item.terminal).toList();
  ShiftingDriverData? dataFor(String key) => _jobs[key] ?? _offers[key];
  String get _root => '${ApiEndpoints.baseUrl}/shifting';
  Future<Map<String, dynamic>> loadEpod(ShiftingDriverData item) async {
    final tripId = item.tripId;
    if (tripId == null) throw StateError('Linked trip unavailable');
    final response = await _api.get(
      ApiEndpoints.tripEpod(tripId),
      requiresAuth: true,
    );
    _checkResponse(response);
    return _data(response);
  }

  String _offerKey(ShiftingDriverData item) =>
      '${item.home ? 'home' : 'office'}:${item.requestId}';
  String _request(ShiftingDriverData item, String action) =>
      '$_root/requests/${Uri.encodeComponent(item.requestId)}/${item.home ? 'home-shifting/' : ''}$action';
  Map<String, dynamic> _data(dynamic payload) {
    if (payload is! Map) return {};
    final value = payload['data'] ?? payload;
    return value is Map ? Map<String, dynamic>.from(value) : {};
  }

  Map<String, dynamic> _bookingData(dynamic payload) {
    final data = _data(payload);
    final nested = data['booking'] ?? data['job'];
    return nested is Map
        ? TripOfferData.mergeData(data, Map<String, dynamic>.from(nested))
        : data;
  }

  void _checkResponse(dynamic response) {
    if (response is Map && response['status'] == false) {
      throw ApiException(
        statusCode: response['statusCode'] is int
            ? response['statusCode'] as int
            : 0,
        message:
            response['message']?.toString() ?? 'Unable to update shifting job',
      );
    }
  }

  void _notify() {
    if (_disposed) return;
    if (_offers.isEmpty) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => _expire());
    }
    notifyListeners();
  }

  void _expire() {
    final expired = _offers.values.where((item) => item.expired).toList();
    if (expired.isEmpty) return;
    for (final item in expired) {
      _dismissed.add(_offerKey(item));
      _offers.remove(item.key);
    }
    _revision++;
    _notify();
  }

  void handleEvent(Map<String, dynamic> event) {
    if (_disposed) return;
    final name = event['event']?.toString() ?? '';
    if (name == 'connect') {
      unawaited(refresh());
      return;
    }
    final home = name.startsWith('home-shifting:');
    final data = _bookingData(event['data']);
    final item = ShiftingDriverData(data, home: home);
    if (item.bookingId.isEmpty) return;
    _revision++;
    if (name.endsWith(':request')) {
      if (item.requestId.isEmpty ||
          item.expired ||
          _dismissed.contains(_offerKey(item)) ||
          _unavailable.contains(item.key) ||
          _jobs.containsKey(item.key)) {
        return;
      }
      _offers[item.key] = ShiftingDriverData(
        TripOfferData.mergeData(_offers[item.key]?.raw ?? {}, data),
        home: home,
      );
    } else if (name.endsWith(':accepted')) {
      if (_unavailable.contains(item.key)) return;
      final previous = _offers.remove(item.key);
      _jobs[item.key] = ShiftingDriverData(
        TripOfferData.mergeData(
          previous?.raw ?? _jobs[item.key]?.raw ?? {},
          data,
        ),
        home: home,
      );
    } else if (name.endsWith(':unavailable') || name.endsWith(':cancelled')) {
      final previous = _offers.remove(item.key);
      _unavailable.add(item.key);
      if (previous != null) _dismissed.add(_offerKey(previous));
      if (name.endsWith(':cancelled')) _jobs.remove(item.key);
    } else if ((name == 'home-shifting:status' || name == 'shifting:status') &&
        _jobs.containsKey(item.key)) {
      _jobs[item.key] = ShiftingDriverData(
        TripOfferData.mergeData(_jobs[item.key]!.raw, data),
        home: home,
      );
    } else {
      return;
    }
    _notify();
  }

  Future<void> refresh() async {
    if (isRefreshing || _disposed) return;
    isRefreshing = true;
    errorMessage = null;
    _recoveryErrors.clear();
    _notify();
    await Future.wait([
      for (final home in [true, false]) _recover(home),
    ]);
    isRefreshing = false;
    _notify();
  }

  Future<void> _recover(bool home) async {
    final revision = _revision;
    final segment = home ? 'home-shifting/' : '';
    try {
      final response = await _api.get(
        '$_root/requests/${segment}nearby',
        requiresAuth: true,
      );
      _checkResponse(response);
      final envelope = response is Map ? response['data'] : null;
      final list = envelope is List
          ? envelope
          : envelope is Map
          ? (envelope['requests'] ?? envelope['offers'] ?? envelope['items'])
          : null;
      if (!_disposed && revision == _revision && list is List) {
        _offers.removeWhere((_, value) => value.home == home);
        for (final raw in list.whereType<Map>()) {
          final item = ShiftingDriverData(
            Map<String, dynamic>.from(raw),
            home: home,
          );
          if (item.bookingId.isNotEmpty &&
              item.requestId.isNotEmpty &&
              !item.expired &&
              !item.terminal &&
              !_dismissed.contains(_offerKey(item)) &&
              !_unavailable.contains(item.key) &&
              !_jobs.containsKey(item.key)) {
            _offers[item.key] = item;
          }
        }
      }
    } catch (error) {
      _error(error, revision, home);
    }
    try {
      final response = await _api.get(
        '$_root/jobs/${segment}active',
        requiresAuth: true,
      );
      _checkResponse(response);
      final raw = _bookingData(response);
      if (!_disposed && revision == _revision) {
        final item = ShiftingDriverData(raw, home: home);
        final previous = dataFor(item.key);
        _jobs.removeWhere((_, value) => value.home == home);
        if (item.bookingId.isNotEmpty &&
            !item.terminal &&
            !_unavailable.contains(item.key)) {
          _jobs[item.key] = ShiftingDriverData(
            TripOfferData.mergeData(previous?.raw ?? {}, raw),
            home: home,
          );
          _offers.remove(item.key);
        }
      }
    } catch (error) {
      // No assigned job is normal while showing a new request.
      if (error is ApiException &&
          error.statusCode == 404 &&
          error.message.toLowerCase().contains('no active')) {
        if (!_disposed && revision == _revision) {
          _jobs.removeWhere((_, value) => value.home == home);
        }
      } else {
        _error(error, revision, home);
      }
    }
  }

  void _error(Object error, int revision, bool home) {
    if (!_disposed && revision == _revision) {
      errorMessage = error is ApiException
          ? error.message
          : 'Unable to load shifting requests';
      _recoveryErrors[home] = errorMessage!;
    }
  }

  Future<bool> accept(ShiftingDriverData item, String vehicleId) async {
    final generation = _generation;
    final id = int.tryParse(vehicleId);
    if (item.expired ||
        item.requestId.isEmpty ||
        id == null ||
        id <= 0 ||
        _offers[item.key]?.requestId != item.requestId) {
      errorMessage = 'Select an active vehicle';
      _actionHome = item.home;
      _actionError = errorMessage;
      _notify();
      return false;
    }
    return _submit(() async {
      final response = await _api.post(_request(item, 'accept'), {
        'vehicleId': id,
      }, requiresAuth: true);
      _checkResponse(response);
      if (_disposed || generation != _generation) return;
      final data = _bookingData(response);
      _jobs[item.key] = ShiftingDriverData(
        TripOfferData.mergeData(item.raw, {
          'status': item.home ? 'driver_assigned' : 'assigned',
          ...data,
        }),
        home: item.home,
      );
      _offers.remove(item.key);
      _dismissed.add(_offerKey(item));
    }, home: item.home);
  }

  Future<bool> decline(ShiftingDriverData item) {
    final generation = _generation;
    return _submit(() async {
      final response = await _api.post(_request(item, 'decline'), {
        'reason': 'not_available',
      }, requiresAuth: true);
      _checkResponse(response);
      if (_disposed || generation != _generation) return;
      _offers.remove(item.key);
      _dismissed.add(_offerKey(item));
    }, home: item.home);
  }

  Future<bool> advance(ShiftingDriverData item) async {
    final generation = _generation;
    final next = dataFor(item.key)?.nextStatus;
    if (next == null) return false;
    return _submit(() async {
      final response = await _api.patch(
        '$_root/jobs/${Uri.encodeComponent(item.bookingId)}/${item.home ? 'home-shifting/' : ''}status',
        {'status': next},
        requiresAuth: true,
      );
      _checkResponse(response);
      if (_disposed || generation != _generation) return;
      _jobs[item.key] = ShiftingDriverData(
        TripOfferData.mergeData(_jobs[item.key]?.raw ?? item.raw, {
          'status': next,
          ..._bookingData(response),
        }),
        home: item.home,
      );
    }, home: item.home);
  }

  Future<bool> _submit(
    Future<void> Function() action, {
    required bool home,
  }) async {
    if (isSubmitting || _disposed) return false;
    final generation = _generation;
    isSubmitting = true;
    errorMessage = null;
    _actionHome = home;
    _actionError = null;
    _revision++;
    _notify();
    try {
      await action();
      return !_disposed && generation == _generation;
    } catch (error) {
      if (!_disposed && generation == _generation) {
        errorMessage = error is ApiException
            ? error.message
            : 'Unable to update shifting job';
        _actionError = errorMessage;
      }
      return false;
    } finally {
      if (generation == _generation) {
        isSubmitting = false;
        _revision++;
        _notify();
      }
    }
  }

  void reset() {
    _generation++;
    _revision++;
    _offers.clear();
    _jobs.clear();
    _dismissed.clear();
    _unavailable.clear();
    _recoveryErrors.clear();
    _actionError = null;
    _actionHome = null;
    errorMessage = null;
    isSubmitting = false;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _subscription.cancel();
    _timer?.cancel();
    super.dispose();
  }
}
