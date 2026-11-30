import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import 'shared_preferences.dart';
import 'auth_session_manager.dart';
import 'auth_token_refresher.dart';
import 'api_response_logger.dart';

class ApiService {
  ApiService({http.Client? client}) : _client = client ?? http.Client();

  /// Accept, Arrived, Start, Complete and Received used to wait forever on a
  /// stalled connection; every JSON call now gives up after this.
  static const Duration requestTimeout = Duration(seconds: 30);
  final http.Client _client;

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
          throw ApiException(statusCode: 0, message: 'surepass_document_error');
        }
        bytes.add(chunk);
      }
      if (bytes.length == 0) {
        throw ApiException(statusCode: 0, message: 'surepass_document_error');
      }
      return bytes.takeBytes();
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
    }

    return headers;
  }

  Future<dynamic> _processResponse(
    http.Response response, {
    required String method,
    required Uri uri,
    bool handleUnauthorized = false,
  }) async {
    ApiResponseLogger.log(response, method: method, uri: uri);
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
    _logRequest('GET', uri);

    final response = await _sendWithRefresh(
      requiresAuth: true,
      headers: headers,
      request: (h) => _client.get(uri, headers: h),
    );
    return _processResponse(response, method: 'GET', uri: uri);
  }

  /// [getOptional] for a POST: a 401 only fails the call.
  Future<dynamic> postOptional(String url, Map<String, dynamic> body) async {
    final uri = Uri.parse(url);
    final headers = await _getHeaders(requiresAuth: true);
    _logRequest('POST', uri);

    final encodedBody = jsonEncode(body);
    final response = await _sendWithRefresh(
      requiresAuth: true,
      headers: headers,
      request: (h) => _client.post(uri, headers: h, body: encodedBody),
    );
    return _processResponse(response, method: 'POST', uri: uri);
  }

  // GET Request
  Future<dynamic> get(String url, {bool requiresAuth = false}) async {
    final uri = Uri.parse(url);
    final headers = await _getHeaders(requiresAuth: requiresAuth);
    _logRequest('GET', uri);

    final response = await _sendWithRefresh(
      requiresAuth: requiresAuth,
      headers: headers,
      request: (h) => _client.get(uri, headers: h),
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

    // Attach Authorization header if token is provided
    final headers = requiresAuth
        ? await _getHeaders(requiresAuth: true)
        : Map<String, String>.from(_headers);
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    _logRequest('POST', uri);

    try {
      // A caller-supplied token is not ours to refresh.
      final response = await _sendWithRefresh(
        requiresAuth: requiresAuth && (token == null || token.isEmpty),
        headers: headers,
        request: (h) => _client.post(uri, headers: h, body: encodedBody),
      );
      return _processResponse(
        response,
        method: 'POST',
        uri: uri,
        handleUnauthorized: requiresAuth || token?.isNotEmpty == true,
      );
    } catch (e) {
      debugPrint('❌ HTTP POST Error: $e');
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
    _logRequest('POST', uri, fields: fields, files: request.files);
    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);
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
      _logRequest('POST', uri, fields: fields, files: request.files);
      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      return _processResponse(
        response,
        method: 'POST',
        uri: uri,
        handleUnauthorized: requiresAuth || suppliedToken.isNotEmpty,
      );
    } catch (error) {
      debugPrint('HTTP multipart POST failed: $error');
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
      _logRequest('PATCH', uri, fields: fields, files: request.files);
      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      return _processResponse(
        response,
        method: 'PATCH',
        uri: uri,
        handleUnauthorized: requiresAuth || suppliedToken.isNotEmpty,
      );
    } catch (error) {
      debugPrint('HTTP multipart PATCH failed: $error');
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
      _logRequest('PUT', uri, fields: fields, files: request.files);
      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);
      return _processResponse(
        response,
        method: 'PUT',
        uri: uri,
        handleUnauthorized: requiresAuth,
      );
    } catch (error) {
      debugPrint('HTTP multipart PUT failed: $error');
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
    _logRequest('PATCH', uri);

    try {
      final response = await _sendWithRefresh(
        requiresAuth: requiresAuth,
        headers: headers,
        request: (h) => _client.patch(uri, headers: h, body: encodedBody),
      );
      return _processResponse(
        response,
        method: 'PATCH',
        uri: uri,
        handleUnauthorized: requiresAuth,
      );
    } catch (e) {
      debugPrint('❌ HTTP PATCH Error: $e');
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
    _logRequest('PUT', uri);

    try {
      final response = await _sendWithRefresh(
        requiresAuth: requiresAuth,
        headers: headers,
        request: (h) => _client.put(uri, headers: h, body: encodedBody),
      );
      return _processResponse(
        response,
        method: 'PUT',
        uri: uri,
        handleUnauthorized: requiresAuth,
      );
    } catch (e) {
      debugPrint('❌ HTTP PUT Error: $e');
      rethrow;
    }
  }

  // DELETE Request
  Future<dynamic> delete(String url, {bool requiresAuth = false}) async {
    final uri = Uri.parse(url);
    final headers = await _getHeaders(requiresAuth: requiresAuth);
    _logRequest('DELETE', uri);

    try {
      final response = await _sendWithRefresh(
        requiresAuth: requiresAuth,
        headers: headers,
        request: (h) => _client.delete(uri, headers: h),
      );
      return _processResponse(
        response,
        method: 'DELETE',
        uri: uri,
        handleUnauthorized: requiresAuth,
      );
    } catch (e) {
      debugPrint('❌ HTTP DELETE Error: $e');
      rethrow;
    }
  }

  /// Sends [request] with [requestTimeout]. When an authenticated call gets
  /// 401, swaps the refresh token for a new access token once and resends;
  /// only a failed refresh reaches [AuthSessionManager.handleUnauthorized].
  /// A 401 is rejected before the server acts, so resending cannot repeat
  /// an action. Timeouts and lost connections are never retried here.
  Future<http.Response> _sendWithRefresh({
    required bool requiresAuth,
    required Map<String, String> headers,
    required Future<http.Response> Function(Map<String, String> headers)
    request,
  }) async {
    final response = await _send(() => request(headers));
    if (!requiresAuth || response.statusCode != 401) return response;
    if (!await AuthTokenRefresher.refresh(client: _client)) return response;
    final accessToken = await AppPreferences.getAccessToken();
    if (accessToken == null || accessToken.isEmpty) return response;
    final retryHeaders = Map<String, String>.from(headers)
      ..['Authorization'] = 'Bearer $accessToken';
    return _send(() => request(retryHeaders));
  }

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(requestTimeout);
    } on TimeoutException {
      throw ApiException(
        statusCode: 408,
        message:
            'The request timed out. Please check your internet and try again.',
        errorCode: 'CLIENT_TIMEOUT',
      );
    } on http.ClientException {
      throw ApiException(
        statusCode: 0,
        message:
            'No internet connection. Please check your network and try again.',
        errorCode: 'CLIENT_OFFLINE',
      );
    }
  }

  void _logRequest(
    String method,
    Uri uri, {
    Map<String, String>? fields,
    List<http.MultipartFile>? files,
  }) {
    if (!kDebugMode) return;
    debugPrint('\n================ [API REQUEST] ================');
    debugPrint('Method : $method');
    debugPrint('Full URL: ${ApiResponseLogger.safeUrl(uri)}');
    // Multipart: field names (sensitive values redacted) and file parts, to
    // check what a form submission actually carried.
    if (fields != null) {
      debugPrint('Fields : ${ApiResponseLogger.safeBody(jsonEncode(fields))}');
    }
    if (files != null) {
      final parts = files
          .map((file) => '${file.field}=${file.filename} (${file.length} B)')
          .join(', ');
      debugPrint('Files  : ${parts.isEmpty ? 'none' : parts}');
    }
    debugPrint('================================================');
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
