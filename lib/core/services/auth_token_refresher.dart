import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../constants/api_endpoints.dart';
import 'shared_preferences.dart';

/// Swaps the stored refresh token for a new access token
/// (`POST /api/v3/auth/refresh`) so an expired access token does not log the
/// partner out in the middle of a trip.
///
/// Swagger documents the route but not its body. The refresh token is sent
/// both as the Bearer token and as `refreshToken` in the body; the backend
/// team should confirm which one it reads (docs/backend-api-gaps.md).
class AuthTokenRefresher {
  AuthTokenRefresher._();

  static const Duration _timeout = Duration(seconds: 15);
  static Future<bool>? _inFlight;

  /// True when a new access token was stored. Concurrent 401s share one
  /// refresh call; the refresh token itself is never logged.
  static Future<bool> refresh({http.Client? client}) {
    return _inFlight ??= _refresh(
      client ?? http.Client(),
    ).whenComplete(() => _inFlight = null);
  }

  static Future<bool> _refresh(http.Client client) async {
    final refreshToken = await AppPreferences.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) return false;
    try {
      final response = await client
          .post(
            Uri.parse(ApiEndpoints.refreshToken),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'Authorization': 'Bearer $refreshToken',
            },
            body: jsonEncode({'refreshToken': refreshToken}),
          )
          .timeout(_timeout);
      debugPrint('Token refresh: HTTP ${response.statusCode}');
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return false;
      }
      final tokens = tokensFrom(jsonDecode(response.body));
      if (tokens == null) return false;
      await AppPreferences.setAccessToken(tokens.accessToken);
      final newRefresh = tokens.refreshToken;
      if (newRefresh != null) await AppPreferences.setRefreshToken(newRefresh);
      return true;
    } catch (error) {
      debugPrint('Token refresh failed: ${error.runtimeType}');
      return false;
    }
  }

  /// Finds `accessToken` (or `token`) at the top level or under
  /// `data`/`result`/`session`/`auth`. A missing refresh token keeps the old one.
  static ({String accessToken, String? refreshToken})? tokensFrom(
    dynamic value,
  ) {
    if (value is! Map) return null;
    final access = (value['accessToken'] ?? value['token'])?.toString().trim();
    if (access != null && access.isNotEmpty) {
      final refresh = value['refreshToken']?.toString().trim();
      return (
        accessToken: access,
        refreshToken: refresh == null || refresh.isEmpty ? null : refresh,
      );
    }
    for (final key in const ['data', 'result', 'session', 'auth']) {
      final nested = tokensFrom(value[key]);
      if (nested != null) return nested;
    }
    return null;
  }
}
