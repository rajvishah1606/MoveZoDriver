import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Logs every HTTP response in debug builds without exposing credentials.
abstract final class ApiResponseLogger {
  static const int _chunkSize = 800;
  static const String _redacted = '[REDACTED]';

  static void log(
    http.Response response, {
    required String method,
    required Uri uri,
  }) {
    if (!kDebugMode) return;

    debugPrint('================ [API RESPONSE] ================');
    debugPrint('Method      : $method');
    debugPrint('Full URL    : ${safeUrl(uri)}');
    debugPrint('Status Code : ${response.statusCode}');
    debugPrint('Response Body:');
    final body = safeBody(response.body);
    if (body.isEmpty) {
      debugPrint('<empty>');
    } else {
      for (var offset = 0; offset < body.length; offset += _chunkSize) {
        final end = offset + _chunkSize < body.length
            ? offset + _chunkSize
            : body.length;
        debugPrint(body.substring(offset, end));
      }
    }
    debugPrint('================================================');
  }

  static String safeUrl(Uri uri) {
    if (uri.queryParametersAll.isEmpty) return uri.toString();
    final parameters = <String, Object>{};
    for (final entry in uri.queryParametersAll.entries) {
      parameters[entry.key] = _isSecretKey(entry.key) ? _redacted : entry.value;
    }
    return uri.replace(queryParameters: parameters).toString();
  }

  static String safeBody(String body) {
    if (body.isEmpty) return '';
    try {
      return jsonEncode(_redact(jsonDecode(body)));
    } on FormatException {
      return body.replaceAll(
        RegExp(r'Bearer\s+[^\s,;]+', caseSensitive: false),
        'Bearer $_redacted',
      );
    }
  }

  static Object? _redact(Object? value) {
    if (value is Map) {
      return value.map(
        (key, item) => MapEntry(
          key,
          _isSecretKey(key.toString()) ? _redacted : _redact(item),
        ),
      );
    }
    if (value is List) return value.map(_redact).toList();
    if (value is String) {
      return value.replaceAll(
        RegExp(r'Bearer\s+[^\s,;]+', caseSensitive: false),
        'Bearer $_redacted',
      );
    }
    return value;
  }

  static bool _isSecretKey(String key) {
    final normalized = key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    return normalized == 'otp' ||
        normalized == 'aadhaarxmldata' ||
        normalized == 'aadhaarnumber' ||
        normalized == 'pannumber' ||
        normalized == 'drivinglicencenumber' ||
        normalized == 'bankaccountnumber' ||
        normalized == 'idnumber' ||
        normalized == 'xml' ||
        normalized == 'xmlurl' ||
        normalized == 'authorization' ||
        normalized == 'apikey' ||
        normalized == 'cookie' ||
        normalized == 'setcookie' ||
        normalized.contains('password') ||
        normalized.contains('secret') ||
        normalized.endsWith('token');
  }
}
