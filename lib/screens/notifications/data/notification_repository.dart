import 'dart:convert';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../models/app_notification.dart';

/// One page of notifications, newest first. [unread] is the server's count
/// across all pages, when it sends one.
typedef NotificationPage = ({
  List<AppNotification> items,
  bool hasMore,
  int? unread,
});

/// Notification data source.
abstract class NotificationRepository {
  /// Notifications per page.
  static const pageSize = 20;

  Future<NotificationPage> notifications({int page = 1});
  Future<void> markRead(String id);
  Future<void> markAllRead();
}

/// The server's inbox: GET /api/v3/notifications (read and unread) and
/// POST /api/v3/notifications/read.
class ApiNotificationRepository implements NotificationRepository {
  ApiNotificationRepository({ApiService? apiService})
    : _api = apiService ?? ApiService();

  final ApiService _api;

  @override
  Future<NotificationPage> notifications({int page = 1}) async {
    final response = await _api.get(
      ApiEndpoints.notifications(
        page: page,
        limit: NotificationRepository.pageSize,
      ),
      requiresAuth: true,
    );
    _check(response);
    final data = response['data'];
    final list = data is List
        ? data
        : data is Map
        ? (data['items'] ??
              data['notifications'] ??
              data['records'] ??
              data['results'])
        : null;
    if (list is! List) {
      throw ApiException(statusCode: 0, message: 'network_error');
    }
    final items = [
      for (final item in list.whereType<Map>())
        AppNotification.fromJson(Map<String, dynamic>.from(item)),
    ];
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
      items: items,
      unread: int.tryParse('${meta['unread'] ?? ''}'),
      hasMore:
          list.isNotEmpty &&
          (pages != null
              ? page < pages
              : list.length >= NotificationRepository.pageSize),
    );
  }

  @override
  Future<void> markRead(String id) async {
    final response = await _api.post(ApiEndpoints.notificationsRead, {
      // Sent back as the server sent it: a number when it is one.
      'notificationIds': [int.tryParse(id) ?? id],
    }, requiresAuth: true);
    _check(response);
  }

  @override
  Future<void> markAllRead() async {
    final response = await _api.post(ApiEndpoints.notificationsRead, {
      'all': true,
    }, requiresAuth: true);
    _check(response);
  }

  static void _check(dynamic response) {
    if (response is! Map || response['status'] == false) {
      throw ApiException(
        statusCode: 0,
        message: response is Map
            ? response['message']?.toString() ?? 'network_error'
            : 'network_error',
      );
    }
  }

  /// A notification's `data`, sent as an object or a JSON string.
  static Map<String, dynamic> payload(dynamic value) {
    if (value is String && value.trim().startsWith('{')) {
      try {
        value = jsonDecode(value);
      } on FormatException {
        return const {};
      }
    }
    return value is Map ? Map<String, dynamic>.from(value) : const {};
  }
}
