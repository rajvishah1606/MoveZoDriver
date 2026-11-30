import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import 'settings_api.dart';

/// One Help & Support topic.
class HelpTopic {
  const HelpTopic({
    required this.id,
    required this.title,
    required this.body,
    this.category = '',
    this.phone = '',
    this.email = '',
    this.whatsapp = '',
    this.updatedAt,
  });

  final String id;
  final String title;

  /// Plain text (HTML from the admin panel is converted).
  final String body;
  final String category;

  /// Contact details, when the topic has them.
  final String phone;
  final String email;
  final String whatsapp;
  final DateTime? updatedAt;

  bool get hasContact =>
      phone.isNotEmpty || email.isNotEmpty || whatsapp.isNotEmpty;

  static HelpTopic fromJson(Map<String, dynamic> item) {
    String text(List<String> keys) {
      for (final key in keys) {
        final value = item[key]?.toString().trim() ?? '';
        if (value.isNotEmpty && value != 'null') return value;
      }
      return '';
    }

    return HelpTopic(
      id: text(['id', '_id', 'uuid']),
      title: text(['title', 'question', 'subject', 'name', 'heading']),
      body: SettingsApi.plainText(
        text(['content', 'answer', 'description', 'body', 'html', 'text']),
      ),
      category: text(['category', 'type', 'section']),
      phone: text(['phone', 'phoneNumber', 'contactNumber', 'mobile']),
      email: text(['email', 'contactEmail', 'supportEmail']),
      whatsapp: text(['whatsapp', 'whatsappNumber']),
      updatedAt: DateTime.tryParse(
        text(['updatedAt', 'publishedAt', 'createdAt']),
      )?.toLocal(),
    );
  }
}

/// GET /api/v3/help-and-support and /:id, with the driver's V3 token.
class HelpSupportApi {
  HelpSupportApi({ApiService? apiService}) : _api = apiService ?? ApiService();

  final ApiService _api;

  Future<List<HelpTopic>> topics() async {
    final response = await _api.get(
      ApiEndpoints.helpAndSupport,
      requiresAuth: true,
    );
    return [for (final item in _items(response)) HelpTopic.fromJson(item)]
        .where((topic) => topic.title.isNotEmpty || topic.body.isNotEmpty)
        .toList();
  }

  /// One topic; null when it doesn't exist or is no longer published (404).
  Future<HelpTopic?> topic(String id) async {
    try {
      final items = _items(
        await _api.get(ApiEndpoints.helpAndSupportItem(id), requiresAuth: true),
      );
      return items.isEmpty ? null : HelpTopic.fromJson(items.first);
    } on ApiException catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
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
        ? (data['items'] ?? data['results'] ?? data['topics'] ?? [data])
        : const [];
    return [
      for (final item in (list as List).whereType<Map>())
        Map<String, dynamic>.from(item),
    ];
  }
}
