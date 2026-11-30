import 'package:flutter/foundation.dart';

import '../constants/api_endpoints.dart';
import 'api_service.dart';

/// Creates the customer-facing live tracking link of a trip.
class TrackingShareService {
  TrackingShareService({ApiService? apiService})
    : _api = apiService ?? ApiService();

  final ApiService _api;

  /// How long a shared link works.
  static const expiresInHours = 24;

  /// A no-login link to [tripId] (`POST /v3/tracking/{tripId}/share`), or
  /// null when the server doesn't give one. A refusal never signs the driver
  /// out: sharing is extra, and they are in the middle of a trip.
  Future<String?> createLink(String tripId) async {
    try {
      final response = await _api
          .postOptional(ApiEndpoints.tripTrackingShare(tripId), {
            'expiresInHours': expiresInHours,
          })
          .timeout(const Duration(seconds: 10));
      return linkFrom(response);
    } catch (error) {
      debugPrint('[Tracking Share] no link for trip $tripId: $error');
      return null;
    }
  }

  /// A URL the reply carries, else the tracking page with its token.
  static String? linkFrom(dynamic response) {
    if (response is! Map || response['status'] == false) return null;
    final data = response['data'];
    final sources = [
      response,
      if (data is Map) ...[
        data,
        for (final key in const ['tracking', 'share'])
          if (data[key] is Map) data[key] as Map,
      ],
    ];
    String? first(List<String> keys) {
      for (final source in sources) {
        for (final key in keys) {
          final value = source[key]?.toString().trim() ?? '';
          if (value.isNotEmpty) return value;
        }
      }
      return null;
    }

    final url = first(const [
      'trackingUrl',
      'publicTrackingUrl',
      'trackingLink',
      'shareUrl',
      'shareLink',
      'publicUrl',
      'url',
      'link',
    ]);
    if (url != null && url.startsWith('http')) return url;
    final token = first(const ['token', 'shareToken', 'publicToken']);
    return token == null
        ? null
        : '${ApiEndpoints.publicTrackingPage}/'
              '${Uri.encodeComponent(token)}';
  }
}
