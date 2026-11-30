import 'package:flutter/material.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/shared_preferences.dart';

class BusinessDetailsProvider extends ChangeNotifier {
  static final RegExp _gstinPattern = RegExp(
    r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$',
  );
  static final RegExp _udyamPattern = RegExp(
    r'^UDYAM-[A-Z]{2}-[0-9]{2}-[0-9]{7}$',
  );

  BusinessDetailsProvider({ApiService? apiService})
    : _apiService = apiService ?? ApiService() {
    gstinController.addListener(_gstinChanged);
    AppPreferences.sessionEnded.addListener(_reset);
  }

  /// Forgets the signed-out account, so the next one starts empty.
  void _reset() {
    _hasExistingDetails = false;
    _isLoading = false;
    _resetGstCheck();
    resetForm();
  }

  final ApiService _apiService;
  final businessNameController = TextEditingController();
  final gstinController = TextEditingController();
  final msmeController = TextEditingController();
  final shippingAddressController = TextEditingController();
  bool _isLoading = false;
  bool _hasExistingDetails = false;
  String? _errorMessage;
  bool _isVerifyingGstin = false;
  bool _disposed = false;
  int _gstinRevision = 0;
  String? _checkedGstin;
  String? _gstVerificationStatus;
  String? _gstVerificationError;
  String? _gstVerifiedName;
  String _lastGstin = '';

  /// The shipping address last filled in from GST verification; replaced
  /// by the next verification unless the driver has edited it since.
  String? _autoFilledAddress;
  bool get isLoading => _isLoading || _isVerifyingGstin;
  bool get isVerifyingGstin => _isVerifyingGstin;
  String? get gstVerificationStatus =>
      _checkedGstin == _normalizedGstin ? _gstVerificationStatus : null;
  bool get isGstinVerified => gstVerificationStatus == 'verified';
  String? get gstVerificationError => _gstVerificationError;
  String? get gstVerifiedName =>
      gstVerificationStatus == null ? null : _gstVerifiedName;
  String get _normalizedGstin => gstinController.text.trim().toUpperCase();

  /// Cursor/selection moves also notify; only a changed value resets the check.
  void _gstinChanged() {
    if (_normalizedGstin == _lastGstin) return;
    _lastGstin = _normalizedGstin;
    _resetGstCheck();
  }

  void _resetGstCheck() {
    _gstinRevision++;
    _checkedGstin = null;
    _gstVerificationStatus = null;
    _gstVerificationError = null;
    _gstVerifiedName = null;
    if (!_disposed) notifyListeners();
  }

  static const _resultStates = {'verified', 'inactive', 'inconclusive'};

  /// Maps the backend's documented HTTP results to user-facing keys.
  static String _verifyErrorKey(ApiException error) {
    final message = error.message.trim();
    // A rejected request says what is wrong (e.g. an invalid GSTIN).
    if ((error.statusCode == 400 || error.statusCode == 422) &&
        message.isNotEmpty) {
      return message;
    }
    return _verifyErrorKeyFor(error.statusCode);
  }

  static String _verifyErrorKeyFor(int statusCode) => switch (statusCode) {
    401 => 'gst_verify_unauthorized',
    403 => 'gst_verify_forbidden',
    503 => 'gst_verify_unavailable',
    500 => 'gst_verify_server_error',
    _ => 'gst_verify_failed',
  };

  /// The registered address from the Surepass GSTIN result: `address` (a
  /// string or parts), or `contact_details.principal.address`.
  static String? _addressFrom(Map data) {
    String? text(dynamic value) {
      if (value is String) {
        final trimmed = value.trim();
        return trimmed.isEmpty || trimmed == 'null' ? null : trimmed;
      }
      if (value is Map) {
        // Address parts, e.g. {bno, flno, st, loc, dst, stcd, pncd}.
        final parts = [
          for (final key in const [
            'building_name',
            'bno',
            'flno',
            'floor',
            'street',
            'st',
            'location',
            'loc',
            'city',
            'district',
            'dst',
            'state',
            'stcd',
            'pincode',
            'pncd',
          ])
            ?text(value[key]),
        ];
        return parts.isEmpty ? null : parts.join(', ');
      }
      return null;
    }

    final contact = data['contact_details'];
    final principal = contact is Map ? contact['principal'] : null;
    return text(data['address']) ??
        text(data['principal_address']) ??
        text(data['principal_place_of_business']) ??
        (principal is Map ? text(principal['address']) : null) ??
        text(data['pradr']);
  }

  static String? _nameFrom(Map data) {
    for (final key in ['legal_name', 'business_name']) {
      final value = data[key]?.toString().trim() ?? '';
      if (value.isNotEmpty && value != 'null') return value;
    }
    return null;
  }

  /// A format match is not verification. Trust only a matching, active server result.
  Future<bool> verifyGstin() async {
    if (isLoading || _disposed) return false;
    _gstVerificationError = gstinErrorKey;
    _checkedGstin = null;
    _gstVerificationStatus = null;
    if (_gstVerificationError != null) {
      notifyListeners();
      return false;
    }
    final gstin = _normalizedGstin;
    final revision = _gstinRevision;
    _isVerifyingGstin = true;
    notifyListeners();
    try {
      dynamic response;
      try {
        response = await _postVerify(gstin);
      } on ApiException catch (error) {
        // The GSTIN is checked against a saved business profile: save the
        // details entered so far, then check again.
        if (!_needsBusinessProfile(error)) rethrow;
        if (businessNameController.text.trim().isEmpty) {
          _gstVerificationError = 'gst_verify_needs_business';
          return false;
        }
        await _saveDetails();
        if (_disposed || revision != _gstinRevision) return false;
        response = await _postVerify(gstin);
      }
      if (_disposed || revision != _gstinRevision) return false;
      if (response is! Map ||
          response['status'] != true ||
          response['data'] is! Map) {
        throw ApiException(statusCode: 0, message: 'gst_verify_failed');
      }
      final data = response['data'] as Map;
      final returned = data['gstin']?.toString().trim().toUpperCase();
      final clientId = data['client_id']?.toString().trim() ?? '';
      final state = data['verification_status']
          ?.toString()
          .trim()
          .toLowerCase();
      final registration =
          data['gstin_status']?.toString().trim().toLowerCase() ?? '';
      if (returned != gstin ||
          clientId.isEmpty ||
          !_resultStates.contains(state) ||
          (state == 'verified' && registration != 'active') ||
          (state == 'inactive' &&
              (registration.isEmpty || registration == 'active')) ||
          (state == 'inconclusive' && registration.isNotEmpty)) {
        throw ApiException(statusCode: 0, message: 'gst_verify_failed');
      }
      _checkedGstin = gstin;
      _gstVerificationStatus = state;
      _gstVerifiedName = _nameFrom(data);
      _fillFromGst(data);
      return isGstinVerified;
    } on ApiException catch (error) {
      if (!_disposed && revision == _gstinRevision) {
        _gstVerificationError = _verifyErrorKey(error);
      }
      return false;
    } catch (_) {
      if (!_disposed && revision == _gstinRevision) {
        _gstVerificationError = 'gst_verify_failed';
      }
      return false;
    } finally {
      _isVerifyingGstin = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<dynamic> _postVerify(String gstin) => _apiService.post(
    ApiEndpoints.verifyBusinessGstin,
    {'gstin': gstin},
    requiresAuth: true,
  );

  /// "An active driver business profile is required".
  static bool _needsBusinessProfile(ApiException error) =>
      error.statusCode == 400 &&
      error.message.toLowerCase().contains('business profile');

  /// Fills the shipping address (and an empty business name) from the GST
  /// record. An address the driver typed themselves is kept.
  void _fillFromGst(Map data) {
    final address = _addressFrom(data);
    final current = shippingAddressController.text.trim();
    if (address != null && (current.isEmpty || current == _autoFilledAddress)) {
      shippingAddressController.text = address;
      _autoFilledAddress = address;
    }
    if (businessNameController.text.trim().isEmpty) {
      final name = data['trade_name']?.toString().trim() ?? '';
      businessNameController.text = name.isNotEmpty && name != 'null'
          ? name
          : _gstVerifiedName ?? '';
    }
  }

  bool get hasExistingDetails => _hasExistingDetails;
  String? get errorMessage => _errorMessage;

  String? get businessNameErrorKey {
    final name = businessNameController.text.trim();
    if (name.isEmpty) return 'field_required';
    return name.length < 2 || name.length > 100 ? 'invalid_company_name' : null;
  }

  String? get gstinErrorKey {
    final value = gstinController.text.trim().toUpperCase();
    if (value.isEmpty) return 'field_required';
    return _gstinPattern.hasMatch(value) ? null : 'invalid_gstin';
  }

  /// MSME is optional; a number that is entered must be a valid Udyam one.
  String? get msmeErrorKey {
    final value = msmeController.text.trim().toUpperCase();
    if (value.isEmpty) return null;
    return _udyamPattern.hasMatch(value) ? null : 'invalid_msme_udyam';
  }

  String? get shippingAddressErrorKey =>
      shippingAddressController.text.trim().isEmpty ? 'field_required' : null;

  String? get validationErrorKey =>
      businessNameErrorKey ??
      gstinErrorKey ??
      msmeErrorKey ??
      shippingAddressErrorKey;

  bool get isValid => validationErrorKey == null;

  void resetForm() {
    _autoFilledAddress = null;
    businessNameController.clear();
    gstinController.clear();
    msmeController.clear();
    shippingAddressController.clear();
    _errorMessage = null;
    notifyListeners();
  }

  Future<bool> load() async {
    if (isLoading) return false;
    _resetGstCheck();
    _setLoading(true);
    _errorMessage = null;
    try {
      final response = await _apiService.get(
        ApiEndpoints.businessDetails,
        requiresAuth: true,
      );
      final data = _extractBusiness(response);
      if (data.isEmpty || !_containsBusinessData(data)) {
        _hasExistingDetails = false;
        _clearControllers();
      } else {
        _hasExistingDetails = true;
        _populate(data);
        _restoreGstVerification(data);
      }
      return true;
    } on ApiException catch (error) {
      if (error.statusCode == 404) {
        _hasExistingDetails = false;
        _clearControllers();
        return true;
      }
      _errorMessage = error.message;
      return false;
    } catch (_) {
      _errorMessage = 'Unable to load business details';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> submit() async {
    if (isLoading) return false;
    final validationError = validationErrorKey;
    if (validationError != null) {
      _errorMessage = validationError;
      notifyListeners();
      return false;
    }
    _setLoading(true);
    _errorMessage = null;
    try {
      await _saveDetails();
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

  /// Saves the driver's business profile with what is entered (empty
  /// optional fields left out): PATCH /users/me/business, new or existing.
  /// POST on that route is for shippers only (a driver gets 403). Throws
  /// [ApiException] on failure.
  Future<void> _saveDetails() async {
    final name = businessNameController.text.trim();
    final gstin = gstinController.text.trim().toUpperCase();
    final msme = msmeController.text.trim().toUpperCase();
    final address = shippingAddressController.text.trim();
    final response = await _apiService.patch(ApiEndpoints.businessDetails, {
      'businessName': name,
      'gstOrPanNumber': gstin,
      if (msme.isNotEmpty) 'msmeUdyamNumber': msme,
      if (address.isNotEmpty) 'address': address,
    }, requiresAuth: true);
    if (response is! Map || response['status'] != true) {
      throw ApiException(
        statusCode: 0,
        message: response is Map
            ? (response['message']?.toString() ??
                  'Unable to save business details')
            : 'Invalid server response',
      );
    }
    _hasExistingDetails = true;
  }

  Map<String, dynamic> _extractBusiness(dynamic response) {
    if (response is! Map) return const {};
    dynamic data = response['data'] ?? response;
    if (data is Map) {
      data =
          data['business'] ?? data['businessDetails'] ?? data['user'] ?? data;
    }
    return data is Map ? Map<String, dynamic>.from(data) : const {};
  }

  bool _containsBusinessData(Map<String, dynamic> data) =>
      _text(data, ['businessName', 'companyName', 'tradeName']).isNotEmpty ||
      _text(data, ['gstin', 'gstOrPanNumber']).isNotEmpty ||
      _text(data, ['msmeUdyamNumber', 'msmeNumber']).isNotEmpty ||
      _text(data, ['shippingAddress', 'address']).isNotEmpty;

  void _populate(Map<String, dynamic> data) {
    businessNameController.text = _text(data, [
      'businessName',
      'companyName',
      'tradeName',
    ]);
    gstinController.text = _text(data, ['gstin', 'gstOrPanNumber']);
    msmeController.text = _text(data, [
      'msmeUdyamNumber',
      'msmeNumber',
      'udyamNumber',
    ]);
    shippingAddressController.text = _text(data, [
      'shippingAddress',
      'address',
    ]);
  }

  /// Restores a saved Surepass result so a same-GSTIN edit keeps its status.
  /// `pending` (GSTIN changed server-side) and unknown values stay unverified.
  void _restoreGstVerification(Map<String, dynamic> data) {
    final gstin = _normalizedGstin;
    final state = _text(data, [
      'gstVerificationStatus',
      'gst_verification_status',
    ]).toLowerCase();
    if (gstin.isEmpty || !_resultStates.contains(state)) return;
    final details = data['surepassGstinDetails'];
    if (details is Map) {
      final returned = details['gstin']?.toString().trim().toUpperCase();
      if (returned != null && returned.isNotEmpty && returned != gstin) return;
    }
    _checkedGstin = gstin;
    _gstVerificationStatus = state;
    _gstVerifiedName = details is Map ? _nameFrom(details) : null;
  }

  String _text(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      final value = data[key]?.toString().trim() ?? '';
      if (value.isNotEmpty && value != 'null') return value;
    }
    return '';
  }

  void _clearControllers() {
    businessNameController.clear();
    gstinController.clear();
    msmeController.clear();
    shippingAddressController.clear();
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    AppPreferences.sessionEnded.removeListener(_reset);
    gstinController.removeListener(_gstinChanged);
    businessNameController.dispose();
    gstinController.dispose();
    msmeController.dispose();
    shippingAddressController.dispose();
    super.dispose();
  }
}
