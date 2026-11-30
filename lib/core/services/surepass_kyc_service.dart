import 'dart:typed_data';
import '../constants/api_endpoints.dart';
import 'api_service.dart';

class DigilockerSession {
  const DigilockerSession({
    required this.clientId,
    required this.sdkToken,
    required this.gateway,
    required this.expiresAt,
  });
  final String clientId;
  final String sdkToken;
  final String gateway;
  final DateTime expiresAt;
  bool get expired => !expiresAt.isAfter(DateTime.now());

  factory DigilockerSession.fromData(Map<String, dynamic> data) {
    final clientId = data['clientId']?.toString().trim() ?? '';
    final token = data['sdkToken']?.toString().trim() ?? '';
    final gateway = data['gateway']?.toString() ?? '';
    final expiry = DateTime.tryParse(data['expiresAt']?.toString() ?? '');
    if (clientId.isEmpty ||
        token.isEmpty ||
        !{'sandbox', 'production'}.contains(gateway) ||
        expiry == null ||
        !expiry.isAfter(DateTime.now())) {
      throw ApiException(statusCode: 0, message: 'surepass_invalid_session');
    }
    return DigilockerSession(
      clientId: clientId,
      sdkToken: token,
      gateway: gateway,
      expiresAt: expiry,
    );
  }
}

/// Uses only MoveZo driver auth. The provider API credential stays server-side.
class SurepassKycService {
  SurepassKycService({ApiService? apiService})
    : _api = apiService ?? ApiService();
  final ApiService _api;

  Map<String, dynamic> _data(dynamic response) {
    if (response is! Map ||
        response['status'] == false ||
        response['success'] == false ||
        response['data'] is! Map) {
      throw ApiException(statusCode: 0, message: 'surepass_response_error');
    }
    return Map<String, dynamic>.from(response['data'] as Map);
  }

  Future<DigilockerSession> initiate() async => DigilockerSession.fromData(
    _data(
      await _api.post(ApiEndpoints.digilockerInitiate, {}, requiresAuth: true),
    ),
  );
  Future<Map<String, dynamic>> status() async =>
      _data(await _api.get(ApiEndpoints.digilockerStatus, requiresAuth: true));
  Future<Uint8List> downloadAadhaar() =>
      _api.getPrivateDocument(ApiEndpoints.digilockerAadhaar);

  /// GET /users/me/kyc/documents: what is stored for Aadhaar, PAN and the
  /// licence.
  Future<Map<String, KycStoredDocument>> documents() async {
    final response = await _api.get(
      ApiEndpoints.kycDocuments,
      requiresAuth: true,
    );
    final data = response is Map ? response['data'] ?? response : null;
    return KycStoredDocument.parseAll(data);
  }

  /// A stored KYC document (Aadhaar XML, PAN or licence PDF), kept in memory
  /// only. PDFs can be larger than the Aadhaar XML.
  Future<Uint8List> downloadDocument(KycStoredDocument document) =>
      _api.getPrivateDocument(
        document.url,
        accept:
            'application/pdf, application/xml, text/xml, image/*, '
            'application/octet-stream',
        maxBytes: 10 * 1024 * 1024,
      );

  /// Intentionally sends no licence/DOB: the server verifies saved identity.
  Future<Map<String, dynamic>> verifyDrivingLicense() async => _data(
    await _api.post(ApiEndpoints.verifyDrivingLicense, {}, requiresAuth: true),
  );
}

/// One entry of GET /users/me/kyc/documents.
class KycStoredDocument {
  const KycStoredDocument({
    required this.type,
    required this.available,
    required this.url,
    this.fileName = '',
    this.size,
    this.date,
  });

  /// 'aadhaar', 'pan' or 'drivingLicence'.
  final String type;
  final bool available;

  /// Absolute URL to fetch the file from.
  final String url;
  final String fileName;
  final int? size;
  final DateTime? date;

  static const types = ['aadhaar', 'pan', 'drivingLicence'];

  static const _fallbackUrls = {
    'aadhaar': ApiEndpoints.digilockerAadhaar,
    'pan': ApiEndpoints.digilockerPan,
    'drivingLicence': ApiEndpoints.digilockerDrivingLicence,
  };

  /// Accepts the documents keyed by type ({aadhaar: {...}, pan: {...}}),
  /// nested under `documents`, or as a list of entries with a `type`.
  static Map<String, KycStoredDocument> parseAll(dynamic data) {
    if (data is Map && data['documents'] != null) data = data['documents'];
    final entries = <String, Map>{};
    if (data is Map) {
      for (final entry in data.entries) {
        final type = _type(entry.key.toString());
        if (type != null && entry.value is Map) entries[type] = entry.value;
      }
    } else if (data is List) {
      for (final item in data.whereType<Map>()) {
        final type = _type(
          (item['type'] ?? item['documentType'] ?? item['name'] ?? '')
              .toString(),
        );
        if (type != null) entries[type] = item;
      }
    }
    return {
      for (final MapEntry(key: type, value: item) in entries.entries)
        type: KycStoredDocument._fromMap(type, item),
    };
  }

  static String? _type(String value) {
    final key = value.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    if (key.contains('aadhaar') || key.contains('aadhar')) return 'aadhaar';
    if (key.contains('pan')) return 'pan';
    if (key.contains('licen') || key == 'dl') return 'drivingLicence';
    return null;
  }

  factory KycStoredDocument._fromMap(String type, Map item) {
    String text(List<String> keys) {
      for (final key in keys) {
        final value = item[key]?.toString().trim() ?? '';
        if (value.isNotEmpty && value != 'null') return value;
      }
      return '';
    }

    final path = text(const [
      'path',
      'url',
      'fetchPath',
      'downloadPath',
      'documentUrl',
      'href',
    ]);
    final availableValue =
        item['available'] ?? item['isAvailable'] ?? item['exists'];
    return KycStoredDocument(
      type: type,
      available: availableValue is bool ? availableValue : path.isNotEmpty,
      // Paths are server-relative, e.g. /api/v3/users/me/kyc/...
      url: path.isEmpty
          ? _fallbackUrls[type]!
          : Uri.parse(ApiEndpoints.baseUrl).resolve(path).toString(),
      fileName: text(const ['fileName', 'filename', 'name']),
      size: int.tryParse(text(const ['size', 'fileSize', 'sizeBytes'])),
      date: DateTime.tryParse(
        text(const [
          'downloadedAt',
          'date',
          'retrievedAt',
          'updatedAt',
          'createdAt',
        ]),
      ),
    );
  }
}
