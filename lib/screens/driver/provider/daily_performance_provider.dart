import 'package:flutter/foundation.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/shared_preferences.dart';

/// Today's numbers from the payouts dashboard.
class DailyPerformance {
  const DailyPerformance({
    required this.earnings,
    required this.completedTrips,
    required this.onlineMinutes,
    this.changePercent,
  });

  /// In rupees.
  final num earnings;
  final int completedTrips;
  final num onlineMinutes;

  /// Earnings change against yesterday, in percent; null when not sent.
  final num? changePercent;

  static num? _number(dynamic value) {
    if (value is num) return value;
    if (value is Map) {
      // Money sent as {amount: …} or {value: …}.
      return _number(value['amount'] ?? value['value'] ?? value['total']);
    }
    return num.tryParse(value?.toString().trim() ?? '');
  }

  /// First number under any of [keys], in [data] or its nested summaries.
  static num? _pick(Map<String, dynamic> data, List<String> keys) {
    final sources = [
      data,
      for (final key in const ['today', 'summary', 'performance', 'stats'])
        if (data[key] is Map) Map<String, dynamic>.from(data[key] as Map),
    ];
    for (final source in sources) {
      for (final key in keys) {
        final value = _number(source[key]);
        if (value != null) return value;
      }
    }
    return null;
  }

  factory DailyPerformance.fromData(Map<String, dynamic> data) {
    // Seconds and hours are the same time sent twice: use one, the exact
    // seconds first.
    final seconds = _pick(data, const ['onlineSeconds', 'online_seconds']);
    final hours = _pick(data, const ['onlineHours', 'online_hours']);
    final minutes =
        _pick(data, const ['onlineMinutes', 'online_minutes']) ??
        (seconds != null ? seconds / 60 : (hours ?? 0) * 60);
    final comparison =
        data['earningsComparison'] ?? data['comparison'] ?? data['vsYesterday'];
    final earnings =
        _pick(data, const [
          'earnings',
          'todayEarnings',
          'totalEarnings',
          'netEarnings',
          'earning',
          'total_earnings',
        ]) ??
        0;
    var change =
        _pick(data, const [
          'earningsChangePercent',
          'changePercent',
          'percentChange',
          'earningsChange',
        ]) ??
        (comparison is Map
            ? _number(
                comparison['percentageChange'] ??
                    comparison['percent'] ??
                    comparison['percentChange'] ??
                    comparison['changePercent'],
              )
            : _number(comparison));
    // A fall may be sent as a positive figure with its direction.
    if (change != null &&
        comparison is Map &&
        comparison['direction'] == 'decrease') {
      change = -change.abs();
    }
    return DailyPerformance(
      // "unit": "minor" means paise.
      earnings: data['unit'] == 'minor' ? earnings / 100 : earnings,
      completedTrips:
          (_pick(data, const [
                    'completedRides',
                    'completedTrips',
                    'tripsCompleted',
                    'completed_trips',
                    'trips',
                  ]) ??
                  0)
              .toInt(),
      onlineMinutes: minutes,
      changePercent: change,
    );
  }
}

class DailyPerformanceProvider extends ChangeNotifier {
  DailyPerformanceProvider({ApiService? apiService})
    : _apiService = apiService ?? ApiService() {
    AppPreferences.sessionEnded.addListener(_reset);
  }

  /// Forgets the signed-out account, so the next one starts empty.
  void _reset() {
    _performance = null;
    _isLoading = false;
    _error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    AppPreferences.sessionEnded.removeListener(_reset);
    super.dispose();
  }

  final ApiService _apiService;

  DailyPerformance? _performance;
  bool _isLoading = false;
  String? _error;

  DailyPerformance? get performance => _performance;
  bool get isLoading => _isLoading;
  String? get error => _error;

  Future<void> load() async {
    if (_isLoading) return;
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      final response = await _apiService.get(
        ApiEndpoints.dailyPerformance,
        requiresAuth: true,
      );
      final data = response is Map ? response['data'] : null;
      if (response is! Map || response['status'] == false || data is! Map) {
        throw ApiException(statusCode: 400, message: 'daily_performance');
      }
      _performance = DailyPerformance.fromData(Map<String, dynamic>.from(data));
    } on ApiException catch (error) {
      debugPrint('[Daily Performance] ${error.statusCode}: ${error.message}');
      _error = 'daily_performance_failed';
    } catch (error) {
      debugPrint('[Daily Performance] $error');
      _error = 'daily_performance_failed';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
