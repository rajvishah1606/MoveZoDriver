import 'package:flutter/foundation.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/utils/phone_number_utils.dart';
import '../../../core/utlis/input_validators.dart';

class SignupProvider extends ChangeNotifier {
  SignupProvider({ApiService? apiService})
    : _apiService = apiService ?? ApiService();

  final ApiService _apiService;

  bool _isLoading = false;
  String? _errorMessage;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  Future<bool> register({
    required String firstName,
    required String lastName,
    required String phone,
    String email = '',
    String? referralCode,
    required bool isBusiness,
  }) async {
    if (!PhoneNumberUtils.isValidIndianMobile(phone)) {
      _errorMessage = 'Invalid phone number';
      notifyListeners();
      return false;
    }
    // Email is optional, but one that is typed must be valid.
    if (InputValidators.optionalEmail(email, 'invalid') != null) {
      _errorMessage = 'Please enter a valid email';
      notifyListeners();
      return false;
    }
    _setLoading(true);
    _errorMessage = null;
    try {
      final body = <String, dynamic>{
        'firstName': firstName.trim(),
        // Optional: sent only when typed.
        if (lastName.trim().isNotEmpty) 'lastName': lastName.trim(),
        'phone': PhoneNumberUtils.toApi(phone),
        'isBusiness': isBusiness,
      };
      // Email is optional: sent only when typed.
      if (email.trim().isNotEmpty) body['email'] = email.trim();
      final referral = referralCode?.trim();
      if (referral != null && referral.isNotEmpty) {
        body['referralCode'] = referral;
      }

      final response = await _apiService.post(
        ApiEndpoints.registerDriver,
        body,
      );
      _validateResponse(response);
      return true;
    } on ApiException catch (error) {
      _errorMessage = error.message;
      return false;
    } catch (_) {
      return false;
    } finally {
      _setLoading(false);
    }
  }

  void _validateResponse(dynamic response) {
    if (response is! Map) {
      throw ApiException(statusCode: 0, message: 'Invalid server response');
    }
    final statusCode =
        int.tryParse(response['statusCode']?.toString() ?? '') ?? 0;
    if (response['status'] != true ||
        (statusCode != 0 && statusCode != 200 && statusCode != 201)) {
      final error = response['error'];
      final message = error is Map
          ? error['message']?.toString()
          : response['message']?.toString();
      throw ApiException(
        statusCode: statusCode,
        message: message ?? 'Registration failed',
      );
    }
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }
}
