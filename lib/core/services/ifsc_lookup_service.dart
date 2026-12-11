import 'dart:convert';

import 'package:http/http.dart' as http;

import 'network_guard.dart';

/// Bank and branch for an IFSC code.
class IfscDetails {
  const IfscDetails({required this.bank, required this.branch, this.city});
  final String bank;
  final String branch;
  final String? city;
}

/// The code is unknown to the IFSC directory.
class IfscNotFoundException implements Exception {
  const IfscNotFoundException();
}

/// Looks up IFSC codes in Razorpay's public IFSC directory
/// (https://ifsc.razorpay.com). It needs no API key and receives only the
/// IFSC code, never account or personal details.
class IfscLookupService {
  IfscLookupService({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  /// Throws [IfscNotFoundException] for an unknown code, and other errors
  /// when the directory cannot be reached.
  Future<IfscDetails> lookup(String ifsc) async {
    final response = await NetworkGuard.run(
      () => _client
          .get(Uri.https('ifsc.razorpay.com', '/$ifsc'))
          .timeout(const Duration(seconds: 8)),
    );
    if (response.statusCode == 404) throw const IfscNotFoundException();
    if (response.statusCode != 200) {
      throw http.ClientException('IFSC lookup failed: ${response.statusCode}');
    }
    final data = jsonDecode(response.body);
    final bank = data is Map ? data['BANK']?.toString().trim() ?? '' : '';
    if (bank.isEmpty) throw const IfscNotFoundException();
    final city = data['CITY']?.toString().trim();
    return IfscDetails(
      bank: bank,
      branch: data['BRANCH']?.toString().trim() ?? '',
      city: city == null || city.isEmpty ? null : city,
    );
  }
}
