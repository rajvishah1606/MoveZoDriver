import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/driver_settings.dart';
import '../../../core/services/shared_preferences.dart';

/// A published Terms & Conditions or Privacy Policy.
class LegalDocument {
  const LegalDocument({
    required this.title,
    required this.body,
    this.updatedAt,
    this.id,
  });

  /// The document's id (e.g. for GET /privacy-policy/:id).
  final String? id;
  final String title;

  /// Plain text (HTML from the admin panel is converted).
  final String body;
  final DateTime? updatedAt;
}

/// One of the driver's account deletion requests.
class AccountDeletionRequest {
  const AccountDeletionRequest({
    required this.id,
    required this.status,
    this.createdAt,
  });

  final String id;

  /// e.g. pending, under_review, approved, rejected, completed.
  final String status;
  final DateTime? createdAt;

  /// Still with the team: a new request can't be made.
  bool get isOpen => !const {'rejected', 'cancelled'}.contains(status);
}

class SettingsApi {
  SettingsApi({ApiService? apiService}) : _api = apiService ?? ApiService();

  final ApiService _api;

  /// PUT: the driver's Job Alerts / Offer Alerts choice. The server must
  /// refuse to turn either off while the driver is online (and report the
  /// stored values back); failures here never block the Settings screen.
  Future<void> syncNotificationPreferences(
    DriverSettings settings, {
    required bool online,
  }) async {
    try {
      await _api.put(ApiEndpoints.notificationPreferences, {
        'jobAlerts': settings.jobUpdates,
        'offerAlerts': settings.offerAlerts,
        'payouts': settings.payouts,
      }, requiresAuth: true);
    } catch (_) {}
  }

  /// GET /terms-and-conditions, with the access token when signed in (the
  /// server answers 401 without it). A 401 here only fails this page; it
  /// doesn't end the session.
  Future<LegalDocument?> termsAndConditions() async {
    final token = await AppPreferences.getAccessToken();
    return _latestDocument(
      ApiEndpoints.termsAndConditions,
      get: token == null || token.isEmpty ? _api.get : _api.getOptional,
    );
  }

  /// GET /api/v3/privacy-policy (public): the newest published policy;
  /// null when none is published (an empty list).
  Future<LegalDocument?> privacyPolicy() =>
      _latestDocument(ApiEndpoints.privacyPolicy, get: _api.get);

  /// GET /api/v3/privacy-policy/:id (public); null when it doesn't exist or
  /// is no longer published (404).
  Future<LegalDocument?> privacyPolicyById(String id) async {
    try {
      final items = _items(await _api.get(ApiEndpoints.privacyPolicyById(id)));
      return items.isEmpty ? null : _document(items.first);
    } on ApiException catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }

  /// The newest published document; null when none is published yet.
  Future<LegalDocument?> _latestDocument(
    String url, {
    required Future<dynamic> Function(String url) get,
  }) async {
    final documents = _items(await get(url)).map(_document).toList();
    if (documents.isEmpty) return null;
    // The list's order isn't guaranteed: the most recently updated wins.
    documents.sort((a, b) {
      final at = a.updatedAt, bt = b.updatedAt;
      if (at == null && bt == null) return 0;
      if (at == null) return 1;
      if (bt == null) return -1;
      return bt.compareTo(at);
    });
    return documents.first;
  }

  static LegalDocument _document(Map<String, dynamic> item) {
    String text(List<String> keys) {
      for (final key in keys) {
        final value = item[key]?.toString().trim() ?? '';
        if (value.isNotEmpty && value != 'null') return value;
      }
      return '';
    }

    final id = text(['id']);
    return LegalDocument(
      id: id.isEmpty ? null : id,
      title: text(['title', 'name', 'heading']),
      body: plainText(text(['content', 'body', 'description', 'html', 'text'])),
      updatedAt: DateTime.tryParse(
        text(['publishedAt', 'updatedAt', 'createdAt']),
      )?.toLocal(),
    );
  }

  Future<List<AccountDeletionRequest>> deletionRequests() async {
    final items = _items(
      await _api.get(ApiEndpoints.deleteAccountRequests, requiresAuth: true),
    );
    return [
      for (final item in items)
        AccountDeletionRequest(
          id: item['id']?.toString() ?? '',
          status: (item['status']?.toString() ?? 'pending').toLowerCase(),
          createdAt: DateTime.tryParse(
            item['createdAt']?.toString() ?? '',
          )?.toLocal(),
        ),
    ];
  }

  /// POST /users/me/delete-account/requests; [reason] is 5–2000 characters.
  Future<void> requestDeletion(String reason) async {
    final response = await _api.post(ApiEndpoints.deleteAccountRequests, {
      'reason': reason,
    }, requiresAuth: true);
    if (response is! Map || response['status'] == false) {
      throw ApiException(statusCode: 0, message: 'delete_account_failed');
    }
  }

  static List<Map<String, dynamic>> _items(dynamic response) {
    if (response is! Map || response['status'] == false) {
      throw ApiException(statusCode: 0, message: 'network_error');
    }
    final data = response['data'];
    final list = data is List
        ? data
        : data is Map
        ? (data['items'] ?? data['requests'] ?? data['results'] ?? [data])
        : const [];
    return [
      for (final item in (list as List).whereType<Map>())
        Map<String, dynamic>.from(item),
    ];
  }

  /// HTML (or plain text) as readable plain text with paragraph breaks.
  static String plainText(String value) {
    final text = value
        .replaceAll(RegExp(r'<\s*br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(
          RegExp(r'</\s*(p|div|li|h[1-6])\s*>', caseSensitive: false),
          '\n\n',
        )
        .replaceAll(RegExp(r'<\s*li[^>]*>', caseSensitive: false), '• ')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'");
    return text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }
}
