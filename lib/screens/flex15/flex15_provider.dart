import 'package:flutter/foundation.dart';

import '../../core/constants/api_endpoints.dart';
import '../../core/services/api_service.dart';
import '../../core/services/shared_preferences.dart';

/// Flex 15 (Wait & Save), driver side: the partner rules, opting in, and
/// reports. The 15-minute window ends before a partner is assigned, so there
/// is no waiting at pickup for a second parcel.
class Flex15Provider extends ChangeNotifier {
  Flex15Provider({ApiService? apiService}) : _api = apiService ?? ApiService() {
    AppPreferences.sessionEnded.addListener(_reset);
  }

  /// Forgets the signed-out account, so the next one starts empty.
  void _reset() {
    _loading = false;
    _error = null;
    _rulesAvailable = false;
    _rulesVersion = '';
    _optedIn = false;
    _strikes = [];
    _notify();
  }

  static const partnerRulesSlug = 'partner-flex-rules';

  final ApiService _api;

  bool _loading = false;
  bool _disposed = false;
  String? _error;
  bool _rulesAvailable = false;
  String _rulesVersion = '';
  bool _optedIn = false;
  List<Map<String, dynamic>> _strikes = [];

  bool get loading => _loading;
  String? get error => _error;
  bool get rulesAvailable => _rulesAvailable;
  String get rulesVersion => _rulesVersion;
  bool get optedIn => _optedIn;

  /// Reports and charges the driver can dispute.
  List<Map<String, dynamic>> get strikes => List.unmodifiable(_strikes);

  static Map<String, dynamic> _data(dynamic response) {
    if (response is Map) {
      final data = response['data'];
      if (data is Map) return Map<String, dynamic>.from(data);
    }
    return {};
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<bool> _run(Future<void> Function() action) async {
    _loading = true;
    _error = null;
    _notify();
    try {
      await action();
      return true;
    } on ApiException catch (e) {
      _error = e.message;
      return false;
    } catch (_) {
      _error = 'Something went wrong. Please try again.';
      return false;
    } finally {
      _loading = false;
      _notify();
    }
  }

  /// Rules version and opt-in state (opt-in is known after [optIn]/[optOut]
  /// or from the strikes feed; the API has no GET for it).
  Future<bool> loadRules() => _run(() async {
    final data = _data(
      await _api.get(ApiEndpoints.flexTerms, requiresAuth: true),
    );
    _rulesAvailable = data['available'] == true;
    _rulesVersion = '${data['partnerRulesVersion'] ?? ''}';
    if (data['optedIn'] is bool) _optedIn = data['optedIn'] as bool;
  });

  Future<bool> acceptRulesAndOptIn({
    required bool twoParcelBagConfirmed,
    required String appVersion,
  }) => _run(() async {
    if (_rulesVersion.isEmpty) {
      throw ApiException(statusCode: 0, message: 'Flex rules unavailable');
    }
    await _api.post(ApiEndpoints.flexTermsAccept, {
      'documentSlug': partnerRulesSlug,
      'documentVersion': _rulesVersion,
      'appVersion': appVersion,
    }, requiresAuth: true);
    final data = _data(
      await _api.post(ApiEndpoints.flexOptIn, {
        'twoParcelBagConfirmed': twoParcelBagConfirmed,
        'rulesVersion': _rulesVersion,
      }, requiresAuth: true),
    );
    _optedIn = data['optedIn'] != false;
  });

  Future<bool> optOut() => _run(() async {
    await _api.delete(ApiEndpoints.flexOptIn, requiresAuth: true);
    _optedIn = false;
  });

  // Strikes ----------------------------------------------------------------

  Future<bool> loadStrikes() => _run(() async {
    final response = await _api.get(
      ApiEndpoints.flexStrikes,
      requiresAuth: true,
    );
    final data = response is Map ? response['data'] : null;
    final list = data is List
        ? data
        : data is Map
        ? (data['strikes'] ?? data['items'] ?? const [])
        : const [];
    _strikes = [
      for (final item in list as List)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  });

  /// Uploads up to five images and returns their evidence keys.
  Future<List<String>> uploadEvidence(List<String> paths) async {
    if (paths.isEmpty) return const [];
    final response = await _api.multipartPostFiles(
      ApiEndpoints.flexStrikeEvidence,
      requiresAuth: true,
      fields: const {},
      files: [for (final p in paths.take(5)) ('files', p)],
    );
    final evidence = _data(response)['evidence'];
    return [
      if (evidence is List)
        for (final e in evidence)
          if (e is Map && e['key'] != null) '${e['key']}',
    ];
  }

  Future<bool> reportIncident({
    required String loadId,
    required String reason,
    List<String> evidencePaths = const [],
  }) =>
      _run(() async {
        final keys = await uploadEvidence(evidencePaths);
        await _api.post(ApiEndpoints.flexStrikes, {
          'orderId': int.tryParse(loadId) ?? loadId,
          'reason': reason,
          if (keys.isNotEmpty) 'evidenceKey': keys.first,
        }, requiresAuth: true);
      }).then((ok) async {
        if (ok) await loadStrikes();
        return ok;
      });

  Future<bool> appeal({
    required String strikeId,
    required String text,
    List<String> evidencePaths = const [],
  }) =>
      _run(() async {
        final keys = await uploadEvidence(evidencePaths);
        await _api.post(ApiEndpoints.flexStrikeAppeal(strikeId), {
          'appeal': text,
          if (keys.isNotEmpty) 'evidenceKey': keys.first,
        }, requiresAuth: true);
      }).then((ok) async {
        if (ok) await loadStrikes();
        return ok;
      });

  @override
  void dispose() {
    _disposed = true;
    AppPreferences.sessionEnded.removeListener(_reset);
    super.dispose();
  }
}
