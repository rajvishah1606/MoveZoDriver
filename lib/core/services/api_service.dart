import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../utils/app_log.dart';
import 'package:http_parser/http_parser.dart';

import 'shared_preferences.dart';
import 'auth_session_manager.dart';
import 'network_guard.dart';

class ApiService {
  /// Private document bytes are never sent to the response logger or persisted.
  Future<Uint8List> getPrivateDocument(
    String url, {
    String accept = 'application/xml, text/xml, application/octet-stream',
    int maxBytes = 2 * 1024 * 1024,
  }) async {
    final headers = await _getHeaders(requiresAuth: true);
    headers['Accept'] = accept;
    final request = http.Request('GET', Uri.parse(url))
      ..headers.addAll(headers)
      ..followRedirects = false;
    final client = http.Client();
    try {
      return await NetworkGuard.run(() async {
        final response = await client
            .send(request)
            .timeout(const Duration(seconds: 30));
        if (response.statusCode != 200) {
          if (response.statusCode == 401) {
            await AuthSessionManager.handleUnauthorized();
          }
          throw ApiException(
            statusCode: response.statusCode,
            message: 'surepass_document_error',
          );
        }
        final bytes = BytesBuilder(copy: false);
        await for (final chunk in response.stream.timeout(
          const Duration(seconds: 30),
        )) {
          if (bytes.length + chunk.length > maxBytes) {
            throw ApiException(
              statusCode: 0,
              message: 'surepass_document_error',
            );
          }
          bytes.add(chunk);
        }
        if (bytes.length == 0) {
          throw ApiException(statusCode: 0, message: 'surepass_document_error');
        }
        return bytes.takeBytes();
      });
    } finally {
      client.close();
    }
  }

  final Map<String, String> _headers = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };
  Future<Map<String, String>> _getHeaders({bool requiresAuth = false}) async {
    final headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    if (requiresAuth) {
      final accessToken = await AppPreferences.getAccessToken();
      // final prefs = await SharedPreferences.getInstance();
      // final token = prefs.getString('access_token');

      if (accessToken == null || accessToken.isEmpty) {
        throw Exception("Access token not found");
      }

      headers['Authorization'] = 'Bearer $accessToken';
      _printToken(accessToken);
    }

    return headers;
  }

  static String? _printedToken;

  /// Debug builds only: the driver's access token, once per new token, for
  /// testing the API (e.g. in Postman). Not through [AppLog], which masks it.
  static void _printToken(String token) {
    if (!kDebugMode || token == _printedToken) return;
    _printedToken = token;
    debugPrint('[DRIVER TOKEN] $token');
  }

  Future<dynamic> _processResponse(
    http.Response response, {
    required String method,
    required Uri uri,
    bool handleUnauthorized = false,
  }) async {
    AppLog.api('${method} ${uri} -> ${response.statusCode} ${response.body}');
    Map<String, dynamic> body = <String, dynamic>{};
    if (response.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) {
          body = Map<String, dynamic>.from(decoded);
        }
      } on FormatException {
        throw ApiException(
          statusCode: response.statusCode,
          message: 'Invalid response received from server',
        );
      }
    }

    switch (response.statusCode) {
      case 200:
        //if (response.body.isEmpty) return {};
        return body;
      case 201:
        // if (response.body.isEmpty) return {};
        return body;
      case 202:
      case 204:
        return body;
      case 400:
        throw ApiException(
          statusCode: body['statusCode'] ?? response.statusCode,
          message: _apiMessage(body, fallback: 'Bad request'),
          errorCode: body['error']?['code']?.toString(),
        );
      case 401:
        if (handleUnauthorized) {
          await AuthSessionManager.handleUnauthorized();
        }
        throw ApiException(
          statusCode: response.statusCode,
          message: _apiMessage(body, fallback: 'Unauthorized'),
          errorCode: body['error']?['code']?.toString(),
        );
      case 403:
        if (body['error'] case {
          'code': DriverOnboardingStatus.errorCode,
          'details': final Map details,
        }) {
          DriverOnboardingStatus.report(Map<String, dynamic>.from(details));
        }
        throw ApiException(
          statusCode: response.statusCode,
          message: _apiMessage(body, fallback: 'Forbidden'),
          errorCode: body['error']?['code']?.toString(),
        );
      case 404:
        throw ApiException(
          statusCode: body['statusCode'] ?? response.statusCode,
          message: _apiMessage(body, fallback: 'Not found'),
          errorCode: body['error']?['code']?.toString(),
        );
      case 409:
        throw ApiException(
          statusCode: response.statusCode,
          message: _apiMessage(body, fallback: 'Conflict'),
          errorCode: body['error']?['code']?.toString(),
        );
      case 422:
        throw ApiException(
          statusCode: response.statusCode,
          message: _apiMessage(body, fallback: 'Invalid request data'),
          errorCode: body['error']?['code']?.toString(),
        );
      case 429:
        throw ApiException(
          statusCode: response.statusCode,
          message: _apiMessage(
            body,
            fallback: 'Too many requests. Try again later.',
          ),
          errorCode: body['error']?['code']?.toString(),
        );
      case 500:
      default:
        throw ApiException(
          statusCode: response.statusCode,
          message: _apiMessage(
            body,
            fallback: 'Server error (${response.statusCode})',
          ),
        );
    }
  }

  String _apiMessage(Map<String, dynamic> body, {required String fallback}) {
    final error = body['error'];
    if (error is Map) {
      final details = error['details'];
      if (details is Map) {
        final validationErrors = details['validationErrors'];
        if (validationErrors is List && validationErrors.isNotEmpty) {
          return validationErrors.first.toString();
        }
      }
      final message = error['message']?.toString().trim();
      if (message != null && message.isNotEmpty) return message;
    }
    final message = body['message']?.toString().trim();
    return message == null || message.isEmpty ? fallback : message;
  }

  /// A signed-in GET for extra, non-essential data: a 401 here only fails the
  /// call and never ends the session.
  Future<dynamic> getOptional(String url) async {
    final uri = Uri.parse(url);
    final headers = await _getHeaders(requiresAuth: true);

    final response = await NetworkGuard.run(
      () => http.get(uri, headers: headers),
    );
    return _processResponse(response, method: 'GET', uri: uri);
  }

  /// [getOptional] for a POST: a 401 only fails the call.
  Future<dynamic> postOptional(String url, Map<String, dynamic> body) async {
    final uri = Uri.parse(url);
    final headers = await _getHeaders(requiresAuth: true);

    final response = await NetworkGuard.run(
      () => http.post(uri, headers: headers, body: jsonEncode(body)),
    );
    return _processResponse(response, method: 'POST', uri: uri);
  }

  // GET Request
  Future<dynamic> get(String url, {bool requiresAuth = false}) async {
    final uri = Uri.parse(url);
    final headers = await _getHeaders(requiresAuth: requiresAuth);

    final response = await NetworkGuard.run(
      () => http.get(uri, headers: headers),
      notify: requiresAuth,
    );
    return _processResponse(
      response,
      method: 'GET',
      uri: uri,
      handleUnauthorized: requiresAuth,
    );
  }

  // POST Request
  Future<dynamic> post(
    String url,
    Map<String, dynamic> body, {
    String? token,
    bool requiresAuth = false,
  }) async {
    final uri = Uri.parse(url);
    final encodedBody = jsonEncode(body);
    AppLog.api('POST $uri body: $encodedBody');

    // Attach Authorization header if token is provided
    final headers = requiresAuth
        ? await _getHeaders(requiresAuth: true)
        : Map<String, String>.from(_headers);
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    try {
      final response = await NetworkGuard.run(
        () => http.post(uri, headers: headers, body: encodedBody),
        notify: requiresAuth || token?.isNotEmpty == true,
      );
      return _processResponse(
        response,
        method: 'POST',
        uri: uri,
        handleUnauthorized: requiresAuth || token?.isNotEmpty == true,
      );
    } catch (e) {
      rethrow;
    }
  }

  /// [multipartPost] with several files, field names may repeat (e.g.
  /// three delivery photos under `files`).
  Future<dynamic> multipartPostFiles(
    String url, {
    required Map<String, String> fields,
    required List<(String field, String path)> files,
    bool requiresAuth = false,
  }) async {
    final uri = Uri.parse(url);
    final headers = <String, String>{'Accept': 'application/json'};
    if (requiresAuth) {
      final accessToken = await AppPreferences.getAccessToken();
      if (accessToken == null || accessToken.trim().isEmpty) {
        throw ApiException(statusCode: 401, message: 'Access token not found');
      }
      headers['Authorization'] = 'Bearer ${accessToken.trim()}';
    }
    final request = http.MultipartRequest('POST', uri)
      ..headers.addAll(headers)
      ..fields.addAll(fields);
    for (final (field, path) in files) {
      request.files.add(await _imageMultipartFile(field, path));
    }
    final response = await NetworkGuard.run(
      () async => http.Response.fromStream(await request.send()),
    );
    return _processResponse(
      response,
      method: 'POST',
      uri: uri,
      handleUnauthorized: requiresAuth,
    );
  }

  Future<dynamic> multipartPost(
    String url, {
    required Map<String, String> fields,
    required Map<String, String> files,
    String? token,
    bool requiresAuth = false,
  }) async {
    final uri = Uri.parse(url);
    final headers = <String, String>{'Accept': 'application/json'};
    final suppliedToken = token?.trim() ?? '';
    if (suppliedToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $suppliedToken';
    } else if (requiresAuth) {
      final accessToken = await AppPreferences.getAccessToken();
      if (accessToken == null || accessToken.trim().isEmpty) {
        throw ApiException(statusCode: 401, message: 'Access token not found');
      }
      headers['Authorization'] = 'Bearer ${accessToken.trim()}';
    }

    final request = http.MultipartRequest('POST', uri)
      ..headers.addAll(headers)
      ..fields.addAll(fields);
    for (final file in files.entries) {
      request.files.add(await _imageMultipartFile(file.key, file.value));
    }

    try {
      final response = await NetworkGuard.run(
        () async => http.Response.fromStream(await request.send()),
      );
      return _processResponse(
        response,
        method: 'POST',
        uri: uri,
        handleUnauthorized: requiresAuth || suppliedToken.isNotEmpty,
      );
    } catch (error) {
      rethrow;
    }
  }

  Future<dynamic> multipartPatch(
    String url, {
    required Map<String, String> fields,
    required Map<String, String> files,
    String? token,
    bool requiresAuth = false,
  }) async {
    final uri = Uri.parse(url);
    final headers = <String, String>{'Accept': 'application/json'};
    final suppliedToken = token?.trim() ?? '';
    if (suppliedToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $suppliedToken';
    } else if (requiresAuth) {
      final accessToken = await AppPreferences.getAccessToken();
      if (accessToken == null || accessToken.trim().isEmpty) {
        throw ApiException(statusCode: 401, message: 'Access token not found');
      }
      headers['Authorization'] = 'Bearer ${accessToken.trim()}';
    }
    final request = http.MultipartRequest('PATCH', uri)
      ..headers.addAll(headers)
      ..fields.addAll(fields);
    for (final file in files.entries) {
      request.files.add(await _imageMultipartFile(file.key, file.value));
    }
    try {
      final response = await NetworkGuard.run(
        () async => http.Response.fromStream(await request.send()),
      );
      return _processResponse(
        response,
        method: 'PATCH',
        uri: uri,
        handleUnauthorized: requiresAuth || suppliedToken.isNotEmpty,
      );
    } catch (error) {
      rethrow;
    }
  }

  Future<dynamic> multipartPut(
    String url, {
    required Map<String, String> fields,
    required Map<String, List<String>> files,
    bool requiresAuth = false,
  }) async {
    final uri = Uri.parse(url);
    final headers = <String, String>{'Accept': 'application/json'};
    if (requiresAuth) {
      final accessToken = await AppPreferences.getAccessToken();
      if (accessToken == null || accessToken.trim().isEmpty) {
        throw ApiException(statusCode: 401, message: 'Access token not found');
      }
      headers['Authorization'] = 'Bearer ${accessToken.trim()}';
    }
    final request = http.MultipartRequest('PUT', uri)
      ..headers.addAll(headers)
      ..fields.addAll(fields);
    for (final entry in files.entries) {
      for (final path in entry.value) {
        request.files.add(await _imageMultipartFile(entry.key, path));
      }
    }
    try {
      final response = await NetworkGuard.run(
        () async => http.Response.fromStream(await request.send()),
      );
      return _processResponse(
        response,
        method: 'PUT',
        uri: uri,
        handleUnauthorized: requiresAuth,
      );
    } catch (error) {
      rethrow;
    }
  }

  Future<http.MultipartFile> _imageMultipartFile(
    String fieldName,
    String path,
  ) {
    final extension = path.split('.').last.toLowerCase();
    final contentType = switch (extension) {
      'jpg' || 'jpeg' => MediaType('image', 'jpeg'),
      'png' => MediaType('image', 'png'),
      'webp' => MediaType('image', 'webp'),
      // Manual Aadhaar verification takes the e-Aadhaar PDF.
      'pdf' => MediaType('application', 'pdf'),
      _ => throw ApiException(
        statusCode: 400,
        message: 'Unsupported file type. Please select JPG, PNG, WEBP or PDF.',
      ),
    };
    return http.MultipartFile.fromPath(
      fieldName,
      path,
      contentType: contentType,
    );
  }

  // PATCH Request
  Future<dynamic> patch(
    String url,
    Map<String, dynamic> body, {
    bool requiresAuth = false,
  }) async {
    final uri = Uri.parse(url);
    final encodedBody = jsonEncode(body);
    final headers = await _getHeaders(requiresAuth: requiresAuth);

    try {
      final response = await NetworkGuard.run(
        () => http.patch(uri, headers: headers, body: encodedBody),
        notify: requiresAuth,
      );
      return _processResponse(
        response,
        method: 'PATCH',
        uri: uri,
        handleUnauthorized: requiresAuth,
      );
    } catch (e) {
      rethrow;
    }
  }

  Future<dynamic> put(
    String url,
    Map<String, dynamic> body, {
    bool requiresAuth = false,
  }) async {
    final uri = Uri.parse(url);
    final encodedBody = jsonEncode(body);
    final headers = await _getHeaders(requiresAuth: requiresAuth);

    try {
      final response = await NetworkGuard.run(
        () => http.put(uri, headers: headers, body: encodedBody),
        notify: requiresAuth,
      );
      return _processResponse(
        response,
        method: 'PUT',
        uri: uri,
        handleUnauthorized: requiresAuth,
      );
    } catch (e) {
      rethrow;
    }
  }

  // DELETE Request
  Future<dynamic> delete(String url, {bool requiresAuth = false}) async {
    final uri = Uri.parse(url);
    final headers = await _getHeaders(requiresAuth: requiresAuth);

    try {
      final response = await NetworkGuard.run(
        () => http.delete(uri, headers: headers),
        notify: requiresAuth,
      );
      return _processResponse(
        response,
        method: 'DELETE',
        uri: uri,
        handleUnauthorized: requiresAuth,
      );
    } catch (e) {
      rethrow;
    }
  }
}

/// The server refused a driver request because onboarding is incomplete
/// (403 `DRIVER_ONBOARDING_INCOMPLETE`). Its `error.details` carry the
/// current flags (`isKycverified`, `isVechicleAdded`, `isBankDetailsAdded`);
/// listeners (the online switch) use them to take the driver offline.
class DriverOnboardingStatus {
  DriverOnboardingStatus._();

  static const errorCode = 'DRIVER_ONBOARDING_INCOMPLETE';

  static final _controller = StreamController<Map<String, dynamic>>.broadcast();

  static Stream<Map<String, dynamic>> get incomplete => _controller.stream;

  static void report(Map<String, dynamic> details) => _controller.add(details);
}

class ApiException implements Exception {
  final int statusCode;
  final String message;
  final String? errorCode;

  ApiException({
    required this.statusCode,
    required this.message,
    this.errorCode,
  });

  @override
  String toString() => message;
}
