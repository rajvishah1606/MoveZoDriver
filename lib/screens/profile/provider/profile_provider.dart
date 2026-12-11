import '../../../core/utils/app_log.dart';
import '../../../core/utils/aadhaar_details.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/utils/name_utils.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/shared_preferences.dart';
import '../../../core/services/vehicle_expiry_reminders.dart';
import '../../../core/services/surepass_kyc_service.dart';
import '../../../core/utils/phone_number_utils.dart';
import '../../../core/utils/image_url_utils.dart';
import '../../../core/utlis/input_validators.dart';

class ProfileProvider extends ChangeNotifier {
  ProfileProvider({ApiService? apiService})
    : _apiService = apiService ?? ApiService() {
    AppPreferences.sessionEnded.addListener(_reset);
  }
  final ApiService _apiService;

  Map<String, dynamic> _user = const {};
  Map<String, dynamic> _kyc = const {};

  /// Business Details (GET /users/me/business), for the GSTIN.
  Map<String, dynamic> _business = const {};
  List<KycStoredDocument> _storedDocuments = const [];
  bool _kycLoaded = false;

  /// The first [load] of this account finished (successfully or not), so the
  /// app knows whether the profile is complete before it shows Home.
  bool _loadAttempted = false;
  bool get loadAttempted => _loadAttempted;
  bool _isLoading = false;
  bool _isSaving = false;
  String? _errorMessage;

  final firstNameController = TextEditingController();
  final lastNameController = TextEditingController();
  final phoneController = TextEditingController();
  final emailController = TextEditingController();
  final dateOfBirthController = TextEditingController();
  XFile? _profileImage;
  int? vehicleCount;
  int? paymentMethodCount;

  /// The driver's vehicles (for the Vehicle Details expiry chip).
  List<Map<String, dynamic>> _vehicles = const [];
  List<Map<String, dynamic>> get vehicles => _vehicles;

  Future<void> loadMenuCounts() async {
    await Future.wait([
      (() async {
        try {
          final response = await _apiService.get(
            ApiEndpoints.vehicles,
            requiresAuth: true,
          );
          final data = response is Map ? response['data'] : null;
          final meta = response is Map ? response['meta'] : null;
          vehicleCount = meta is Map && meta['total'] is num
              ? (meta['total'] as num).toInt()
              : data is List
              ? data.length
              : null;
          final list = data is List
              ? data
              : data is Map
              ? (data['items'] ?? data['vehicles'] ?? const [])
              : const [];
          _vehicles = [
            for (final item in (list as List).whereType<Map>())
              Map<String, dynamic>.from(item),
          ];
          unawaited(VehicleExpiryReminders.schedule(_vehicles));
        } catch (_) {
          vehicleCount = null;
        }
      })(),
      (() async {
        try {
          final response = await _apiService.get(
            ApiEndpoints.payoutAccount,
            requiresAuth: true,
          );
          dynamic data = response is Map ? response['data'] : null;
          if (data is Map) {
            data = data['payoutAccount'] ?? data['account'] ?? data;
          }
          paymentMethodCount = data is List
              ? data.length
              : data is Map &&
                    (data['method'] != null ||
                        data['bankAccountNumber'] != null ||
                        data['upiId'] != null)
              ? 1
              : 0;
        } on ApiException catch (e) {
          paymentMethodCount = e.statusCode == 404 ? 0 : null;
        } catch (_) {
          paymentMethodCount = null;
        }
      })(),
    ]);
    notifyListeners();
  }

  Map<String, dynamic> get user => _user;
  Map<String, dynamic> get kyc => _kyc;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get errorMessage => _errorMessage;
  // Storage URLs use public access or their own signed query parameters.
  // The MoveZo API bearer token must not be sent to the S3 image host.
  Map<String, String> get imageHeaders => const {};
  XFile? get profileImage => _profileImage;
  String get fullName => _value('fullName').isNotEmpty
      ? _value('fullName')
      : '${_value('firstName')} ${_value('lastName')}'.trim();

  /// The name verified in KYC (Aadhaar), else the profile name. A bank
  /// account's holder name must match it.
  String get kycName {
    for (final key in const [
      'aadhaarName',
      'nameAsPerAadhaar',
      'aadhaarHolderName',
      'kycName',
    ]) {
      final text = _textValue(_findValue(_kyc, key));
      if (text.isNotEmpty && text != 'null') return text;
    }
    return fullName;
  }

  /// The name as shown on screen: each word starts with a capital.
  String get displayName => capitalizeName(fullName);

  String get firstName => capitalizeName(
    _value('firstName').isNotEmpty
        ? _value('firstName')
        : fullName.split(' ').firstOrNull ?? '',
  );

  /// The last name as shown on screen, with a capital.
  String get lastName => capitalizeName(_value('lastName'));
  String get phone => _value('phone');
  String get email => _value('email');
  String get businessName => _value('businessName').isNotEmpty
      ? _value('businessName')
      : _value('companyName');

  /// The GSTIN from Business Details (`gstin` / `gstOrPanNumber`), else
  /// one on the profile.
  String get gstin {
    final saved = _textValue(_business['gstin'] ?? _business['gstOrPanNumber']);
    return (saved.isNotEmpty ? saved : _textValue(_findValue(_user, 'gstin')))
        .toUpperCase();
  }

  bool get hasGstin => gstin.isNotEmpty;

  /// DD/MM/YYYY, whichever name the server used (both are YYYY-MM-DD).
  String get dateOfBirth => _displayDate(
    _value('dateOfBirth').isNotEmpty ? _value('dateOfBirth') : _value('dob'),
  );
  String get profileImageUrl {
    for (final key in [
      'profileImageUrl',
      'profileImage',
      'profileImageFile',
      'profileImageKey',
      'profilePhotoUrl',
      'avatarUrl',
    ]) {
      final url = ImageUrlUtils.resolve(_findValue(_user, key));
      if (url.isNotEmpty) return url;
    }
    return '';
  }

  String kycValue(String key) {
    final aliases = <String>[
      key,
      if (key.endsWith('File'))
        for (final suffix in const [
          'FileKey',
          'FileUrl',
          'Key',
          'Url',
          'ImageKey',
          'ImageUrl',
          'Image',
          'Path',
          '',
        ])
          key.replaceFirst(RegExp(r'File$'), suffix),
      // The backend spells it "license" in places (driving-license/verify).
      if (key.contains('Licence')) key.replaceAll('Licence', 'License'),
    ];
    for (final alias in aliases) {
      final value = _findValue(_kyc, alias) ?? _findValue(_user, alias);
      final text = _textValue(value);
      if (text.isNotEmpty && text != 'null') return text;
    }
    return '';
  }

  /// A verified flag read from the KYC record's own top level only: a
  /// nested or unrelated field must never mark a document verified.
  bool _flag(String key) {
    final expected = _normalizedKey(key);
    for (final entry in _kyc.entries) {
      if (_normalizedKey(entry.key.toString()) == expected) {
        return entry.value == true;
      }
    }
    return false;
  }

  bool _isTrue(dynamic value) =>
      value == true ||
      const {'verified', 'approved'}.contains(value?.toString().toLowerCase());

  /// Overall KYC approved by the backend (shown as VERIFIED on the profile).
  bool get isKycVerified {
    // The status endpoint's overall decision wins, when it was read.
    final status = _documentStatus['kycStatus'];
    if (status != null) return _isTrue(status);
    return _isTrue(_findValue(_kyc, 'kycStatus')) ||
        _isTrue(_findValue(_user, 'kycStatus')) ||
        _isTrue(_findValue(_user, 'isVerified'));
  }

  /// Aadhaar, PAN and driving licence are all Verified (none Pending with
  /// an admin): the green "Verified" badge on Profile.
  bool get allKycDocumentsVerified =>
      kycLoaded && isAadhaarVerified && isPanVerified && isLicenceVerified;

  bool get isGstinVerified =>
      hasGstin &&
      (_isTrue(
            _business['gstVerificationStatus'] ??
                _business['gst_verification_status'],
          ) ||
          _isTrue(_findValue(_user, 'gstinVerified')) ||
          _isTrue(_findValue(_user, 'gstinStatus')) ||
          _isTrue(_findValue(_user, 'gstinVerificationStatus')));

  /// DigiLocker onboarding skips PAN and licence; they are added from Profile.
  bool get needsPanAndLicence =>
      kycValue('panNumber').isEmpty || kycValue('drivingLicenceNumber').isEmpty;

  String kycImageUrl(String key) {
    final value = kycValue(key);
    return ImageUrlUtils.resolve(value);
  }

  String _textValue(dynamic value) {
    if (value == null) return '';
    if (value is Map) {
      const preferredKeys = [
        'url',
        'fileUrl',
        'imageUrl',
        'path',
        'location',
        'key',
      ];
      for (final key in preferredKeys) {
        final nested = _findValue(value, key);
        final text = _textValue(nested);
        if (text.isNotEmpty) return text;
      }
      return '';
    }
    if (value is List) {
      for (final item in value) {
        final text = _textValue(item);
        if (text.isNotEmpty) return text;
      }
      return '';
    }
    return value.toString().trim();
  }

  dynamic _findValue(dynamic source, String key) {
    final expected = _normalizedKey(key);
    if (source is Map) {
      for (final entry in source.entries) {
        if (_normalizedKey(entry.key.toString()) == expected) {
          return entry.value;
        }
      }
      for (final value in source.values) {
        final found = _findValue(value, key);
        if (found != null) return found;
      }
    } else if (source is List) {
      for (final value in source) {
        final found = _findValue(value, key);
        if (found != null) return found;
      }
    }
    return null;
  }

  String _normalizedKey(String value) =>
      value.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');

  String _value(String key) => _user[key]?.toString().trim() ?? '';

  Future<void> load({bool refresh = true}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    final session = AppPreferences.sessionEnded.value;
    final cached = await AppPreferences.getUser();
    if (cached != null) _setUser(cached);
    if (refresh) {
      try {
        final response = await _apiService.get(
          ApiEndpoints.driverProfile,
          requiresAuth: true,
        );
        final data = _responseData(response);
        // Logged out while loading: keep nothing of the old account.
        if (session != AppPreferences.sessionEnded.value) return _reset();
        _setUser(data);
        // The Online switch depends on these flags: tell the Home screen
        // now, not after the KYC, business and count requests below.
        notifyListeners();
        await AppPreferences.saveUser(_user);
        await _loadKyc();
        // KYC "approved" arrives here: the Home screen re-checks Online.
        notifyListeners();
        await loadBusiness();
        await loadMenuCounts();
        if (session != AppPreferences.sessionEnded.value) return _reset();
      } on ApiException catch (error) {
        _errorMessage = error.message;
      } catch (_) {
        _errorMessage = 'Unable to load profile';
      }
    }
    _isLoading = false;
    _loadAttempted = true;
    notifyListeners();
  }

  Future<void> _loadKyc() async {
    try {
      final response = await _apiService.get(
        ApiEndpoints.submitKyc,
        requiresAuth: true,
      );
      _kyc = _extractKyc(response);
      await Future.wait([_loadStoredDocuments(), _loadDocumentStatus()]);
      _kycLoaded = true;
    } on ApiException catch (error) {
      // No KYC record yet (e.g. DigiLocker onboarding): not an error.
      if (error.statusCode == 404 || error.errorCode == 'NOT_FOUND') {
        _kyc = const {};
        _storedDocuments = const [];
        _documentStatus = const {};
        _kycLoaded = true;
        return;
      }
      _errorMessage = error.message;
    } catch (_) {
      _errorMessage = 'Unable to load KYC details';
      // Some API environments return KYC inside /users/me instead of exposing
      // a separate GET endpoint. Keep that already-loaded data in this case.
    }
  }

  /// Fetches the KYC documents, sharing this provider's API client.
  late final SurepassKycService kycService = SurepassKycService(
    apiService: _apiService,
  );

  /// Each document's review state (GET /users/me/kyc/digilocker/status).
  Map<String, dynamic> _documentStatus = const {};

  Future<void> _loadDocumentStatus() async {
    try {
      _documentStatus = await kycService.status();
    } catch (_) {
      // The KYC record's own statuses, if any, are used.
      _documentStatus = const {};
    }
  }

  /// GET /users/me/kyc/documents; on failure the KYC shows as fields.
  Future<void> _loadStoredDocuments() async {
    try {
      final documents = await kycService.documents();
      _storedDocuments = [
        for (final type in KycStoredDocument.types)
          if (documents[type] case final document? when document.available)
            document,
      ];
    } catch (_) {
      _storedDocuments = const [];
    }
  }

  /// Verified KYC documents stored on the server (Aadhaar, PAN, licence),
  /// shown as ID cards instead of their fields.
  List<KycStoredDocument> get storedDocuments => _storedDocuments;

  bool hasStoredDocument(String type) =>
      _storedDocuments.any((document) => document.type == type);

  /// `<type>VerificationStatus`, from the KYC record, else the status
  /// endpoint.
  ///
  /// Surepass verified (surepass_verified) counts as Verified.
  String _status(String type) {
    final key = '${type}VerificationStatus';
    // The KYC record (GET /users/me/kyc) first: an admin approval shows
    // there as "admin_verified".
    // The backend also spells it "License".
    final alias = key.replaceAll('Licence', 'License');
    final status = _textValue(
      _findValue(_kyc, key) ??
          _findValue(_kyc, alias) ??
          _documentStatus[key] ??
          _documentStatus[alias],
    ).toLowerCase();
    return status;
  }

  /// Verified by DigiLocker, Surepass or an admin.
  bool _statusVerified(String type) => const {
    'digilocker_verified',
    'surepass_verified',
    'admin_verified',
  }.contains(_status(type));

  /// Uploaded manually and waiting for an admin.
  bool isUnderReview(String type) => _status(type) == 'admin_review_pending';

  /// Rejected by an admin: the driver must upload it again (DA-12).
  bool isRejected(String type) => _status(type) == 'admin_rejected';

  /// With an admin or rejected: not verified, even with a stored file (a
  /// manual upload is stored for review before it is approved).
  bool _awaitingAdmin(String type) =>
      const {'admin_review_pending', 'admin_rejected'}.contains(_status(type));

  /// The PAN passed its check (the KYC record says "surepassPanVerified").
  bool get isPanVerified =>
      !_awaitingAdmin('pan') &&
      ((hasStoredDocument('pan') && _documentStatus['panVerified'] != false) ||
          _flag('surepassPanVerified') ||
          _flag('panVerified') ||
          _statusVerified('pan'));

  bool get isAadhaarVerified =>
      !_awaitingAdmin('aadhaar') &&
      ((hasStoredDocument('aadhaar') &&
              _documentStatus['aadhaarVerified'] != false) ||
          _flag('surepassAadhaarVerified') ||
          _flag('aadhaarVerified') ||
          _statusVerified('aadhaar'));

  bool get isLicenceVerified =>
      !_awaitingAdmin('drivingLicence') &&
      ((hasStoredDocument('drivingLicence') &&
              _documentStatus['drivingLicenceVerified'] != false) ||
          _flag('surepassDrivingLicenceVerified') ||
          _flag('drivingLicenceVerified') ||
          _statusVerified('drivingLicence'));

  /// The saved Aadhaar number masked like the card, "XXXX XXXX 1234".
  String get maskedAadhaar {
    for (final key in const [
      'maskedAadhaar',
      'aadhaarMasked',
      'aadhaarNumber',
    ]) {
      final value = kycValue(key).replaceAll(RegExp(r'\s'), '').toUpperCase();
      if (value.length < 4) continue;
      final last4 = value.substring(value.length - 4);
      if (!RegExp(r'^\d{4}$').hasMatch(last4)) continue;
      return 'XXXX XXXX $last4';
    }
    return '';
  }

  /// The KYC was loaded (a driver with none counts); until then, and after a
  /// failed load, nothing is said about it being incomplete.
  bool get kycLoaded => _kycLoaded;

  /// Translation keys of the KYC documents not verified yet.
  /// (One with an admin isn't: there is nothing for the driver to do.)
  List<String> get pendingKycDocuments => [
    if (!isAadhaarVerified && !isUnderReview('aadhaar')) 'aadhaar',
    if (!isPanVerified && !isUnderReview('pan')) 'pan',
    if (!isLicenceVerified && !isUnderReview('drivingLicence'))
      'driving_licence',
  ];

  /// Approved, or Aadhaar, PAN and licence all verified (awaiting review).
  bool get isKycComplete => isKycVerified || pendingKycDocuments.isEmpty;

  Map<String, dynamic> _extractKyc(dynamic response) {
    if (response is! Map) {
      throw ApiException(statusCode: 0, message: 'Invalid KYC response');
    }
    dynamic value = response['data'] ?? response;
    if (value is List && value.isNotEmpty) value = value.first;
    if (value is Map) {
      value = value['kyc'] ?? value['kycDetails'] ?? value;
    }
    if (value is! Map) {
      throw ApiException(statusCode: 0, message: 'KYC data is missing');
    }
    return Map<String, dynamic>.from(value);
  }

  void prepareEdit() {
    firstNameController.text = capitalizeName(_value('firstName'));
    lastNameController.text = capitalizeName(_value('lastName'));
    phoneController.text = PhoneNumberUtils.localDigits(phone);
    emailController.text = email;
    dateOfBirthController.text = dateOfBirth;
  }

  void setProfileImage(XFile value) {
    _profileImage = value;
    notifyListeners();
  }

  Future<bool> uploadProfileImage(XFile image) async {
    if (_isSaving) return false;
    _profileImage = image;
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final response = await _apiService.multipartPatch(
        ApiEndpoints.driverProfileImage,
        fields: const {},
        files: {'file': image.path},
        requiresAuth: true,
      );
      _setUser(_responseData(response));
      await AppPreferences.saveUser(_user);
      _profileImage = null;
      return true;
    } on ApiException catch (error) {
      _errorMessage = error.message;
      return false;
    } catch (_) {
      _errorMessage = 'Unable to upload profile image';
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  void resetEditForm() {
    firstNameController.clear();
    lastNameController.clear();
    phoneController.clear();
    emailController.clear();
    dateOfBirthController.clear();
    _profileImage = null;
    _errorMessage = null;
    notifyListeners();
  }

  /// The typed date of birth: empty (optional), or a real DD/MM/YYYY date
  /// from 1954 up to 21 years before [now], as the picker allows.
  String? dateOfBirthErrorKey({DateTime? now}) {
    final text = dateOfBirthController.text.trim();
    if (text.isEmpty) return null;
    final DateTime date;
    try {
      date = DateFormat('dd/MM/yyyy').parseStrict(text);
    } on FormatException {
      return 'invalid_date_of_birth';
    }
    final today = DateUtils.dateOnly(now ?? DateTime.now());
    final adultYear = today.year - 20;
    final lastDay = DateUtils.getDaysInMonth(adultYear, today.month);
    final latest = DateTime(
      adultYear,
      today.month,
      today.day > lastDay ? lastDay : today.day,
    );
    if (date.isBefore(DateTime(1954)) || date.isAfter(latest)) {
      return 'dob_out_of_range';
    }
    return null;
  }

  /// The first problem with the typed name or email, as a translation key.
  String? get editFieldErrorKey {
    if (!identityLocked) {
      if (!InputValidators.isValidPersonName(firstNameController.text)) {
        return 'invalid_first_name';
      }
      if (!InputValidators.isValidPersonName(lastNameController.text)) {
        return 'invalid_last_name';
      }
    }
    return InputValidators.optionalEmail(emailController.text, 'invalid_email');
  }

  /// Name and date of birth are fixed once KYC is verified (FV-246, FV-248).
  bool get identityLocked =>
      isKycVerified ||
      allKycDocumentsVerified ||
      _isTrue(_findValue(_user, 'isKycverified'));

  bool get isEditValid =>
      // Email is optional.
      identityLocked ||
      (firstNameController.text.trim().isNotEmpty &&
          lastNameController.text.trim().isNotEmpty);

  /// The date of birth as the licence check takes it (YYYY-MM-DD): the
  /// saved one, else the typed DD/MM/YYYY; empty when there is none.
  String get dateOfBirthForApi {
    final saved = _value('dateOfBirth').isNotEmpty
        ? _value('dateOfBirth')
        : _value('dob');
    // Saved as YYYY-MM-DD (or DD/MM/YYYY), else what was typed.
    DateTime? dayFirst(String text) {
      try {
        return DateFormat('dd/MM/yyyy').parseStrict(text.trim());
      } on FormatException {
        return null;
      }
    }

    final date =
        DateTime.tryParse(saved) ??
        dayFirst(saved) ??
        dayFirst(dateOfBirthController.text);
    return date == null ? '' : DateFormat('yyyy-MM-dd').format(date);
  }

  /// The profile has a date of birth (licence verification needs one).
  bool get hasDateOfBirth =>
      _value('dateOfBirth').isNotEmpty || _value('dob').isNotEmpty;

  /// Saves only the typed date of birth (DD/MM/YYYY) as `dob`; false (with
  /// [errorMessage]) if it couldn't be saved.
  Future<bool> saveDateOfBirth() async {
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final dob = _apiDate(dateOfBirthController.text.trim());
      final response = await _apiService.patch(ApiEndpoints.driverProfile, {
        'dob': dob,
      }, requiresAuth: true);
      // The response may be partial; keep the rest of the profile.
      _setUser({..._user, ..._responseData(response), 'dob': dob});
      await AppPreferences.saveUser(_user);
      return true;
    } on ApiException catch (error) {
      _errorMessage = error.message;
      return false;
    } catch (_) {
      _errorMessage = 'Unable to update profile';
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  /// Saves the verified Aadhaar name and date of birth on the profile. Never
  /// fails the KYC step it runs in: a refused update is only logged.
  Future<void> updateFromAadhaar(AadhaarDetails aadhaar) async {
    // An all-capitals name is re-cased; mixed case ("D'Souza") is kept.
    final name = aadhaar.name == aadhaar.name.toUpperCase()
        ? aadhaar.name.toLowerCase()
        : aadhaar.name;
    final words = capitalizeName(name).split(' ');
    final dob = aadhaar.dob == null
        ? ''
        : DateFormat('yyyy-MM-dd').format(aadhaar.dob!);
    final changes = <String, dynamic>{
      if (words.first.isNotEmpty) 'firstName': words.first,
      if (words.length > 1) 'lastName': words.skip(1).join(' '),
      if (dob.isNotEmpty) 'dateOfBirth': dob,
    };
    // Already saved: nothing to send.
    changes.removeWhere((key, value) => _value(key).startsWith('$value'));
    if (changes.isEmpty) return;
    final session = AppPreferences.sessionEnded.value;
    try {
      await _apiService.patch(
        ApiEndpoints.driverProfile,
        changes,
        requiresAuth: true,
      );
      final refreshed = await _apiService.get(
        ApiEndpoints.driverProfile,
        requiresAuth: true,
      );
      if (session != AppPreferences.sessionEnded.value) return;
      _setUser(_responseData(refreshed));
      await AppPreferences.saveUser(_user);
      notifyListeners();
    } catch (error) {
      AppLog.error('Profile update from Aadhaar failed', error);
    }
  }

  Future<bool> updateProfile() async {
    _isSaving = true;
    _errorMessage = null;
    notifyListeners();
    try {
      // The phone is the login identity and is never sent from here.
      final body = <String, dynamic>{
        if (!identityLocked) ...{
          'firstName': capitalizeName(firstNameController.text),
          'lastName': capitalizeName(lastNameController.text),
        },
      };
      // Email is optional: sent only when typed.
      if (emailController.text.trim().isNotEmpty) {
        body['email'] = emailController.text.trim();
      }
      if (dateOfBirthController.text.trim().isNotEmpty &&
          !(identityLocked && hasDateOfBirth)) {
        body['dateOfBirth'] = _apiDate(dateOfBirthController.text.trim());
      }
      final response = await _apiService.patch(
        ApiEndpoints.driverProfile,
        body,
        requiresAuth: true,
      );
      _setUser(_responseData(response));
      await AppPreferences.saveUser(_user);
      if (_profileImage != null) {
        final imageResponse = await _apiService.multipartPatch(
          ApiEndpoints.driverProfileImage,
          fields: const {},
          files: {'file': _profileImage!.path},
          requiresAuth: true,
        );
        _setUser(_responseData(imageResponse));
        await AppPreferences.saveUser(_user);
        _profileImage = null;
      }
      final refreshed = await _apiService.get(
        ApiEndpoints.driverProfile,
        requiresAuth: true,
      );
      _setUser(_responseData(refreshed));
      await AppPreferences.saveUser(_user);
      return true;
    } on ApiException catch (error) {
      _errorMessage = error.message;
      return false;
    } catch (_) {
      _errorMessage = 'Unable to update profile';
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  /// Reloads Business Details (GET /users/me/business); none (404) is
  /// empty.
  Future<void> loadBusiness() async {
    try {
      final response = await _apiService.get(
        ApiEndpoints.businessDetails,
        requiresAuth: true,
      );
      dynamic data = response is Map ? response['data'] ?? response : null;
      if (data is Map) {
        data =
            data['business'] ?? data['businessDetails'] ?? data['user'] ?? data;
      }
      _business = data is Map ? Map<String, dynamic>.from(data) : const {};
    } on ApiException catch (error) {
      if (error.statusCode == 404) _business = const {};
    } catch (_) {
      // Keep what was loaded; the GSTIN row still shows the profile value.
    }
    notifyListeners();
  }

  Map<String, dynamic> _responseData(dynamic response) {
    if (response is! Map) {
      throw ApiException(statusCode: 0, message: 'Invalid server response');
    }
    final rawData = response['data'];
    if (rawData is Map) {
      final user = rawData['user'];
      return Map<String, dynamic>.from(user is Map ? user : rawData);
    }
    return Map<String, dynamic>.from(response);
  }

  void _setUser(Map<String, dynamic> value) {
    // Profile PATCH/upload responses may return a new storage key while the
    // cached profile still contains an older URL. Keep one canonical value
    // so the URL getter cannot select that stale image ahead of the new key.
    const imageFields = [
      'profileImageUrl',
      'profileImageKey',
      'profileImage',
      'profileImageFile',
      'profilePhotoUrl',
      'avatarUrl',
    ];
    String? incomingImage;
    for (final key in imageFields) {
      final resolved = ImageUrlUtils.resolve(_findValue(value, key));
      if (resolved.isNotEmpty) {
        incomingImage = resolved;
        break;
      }
    }
    _user = {..._user, ...Map<String, dynamic>.from(value)};
    if (incomingImage != null) _user['profileImageUrl'] = incomingImage;
    final rawKyc = value['kyc'];
    _kyc = rawKyc is Map
        ? Map<String, dynamic>.from(rawKyc)
        : Map<String, dynamic>.from(value);
  }

  String _apiDate(String value) {
    try {
      return DateFormat(
        'yyyy-MM-dd',
      ).format(DateFormat('dd/MM/yyyy').parseStrict(value));
    } on FormatException {
      throw ApiException(statusCode: 0, message: 'Invalid date of birth');
    }
  }

  String _displayDate(String value) {
    try {
      return DateFormat('dd/MM/yyyy').format(DateTime.parse(value));
    } catch (_) {
      return value;
    }
  }

  Future<void> logout() => AppPreferences.clearSession();

  /// Forgets the signed-out account, so the next one starts empty.
  void _reset() {
    _user = const {};
    _kyc = const {};
    _business = const {};
    _storedDocuments = const [];
    _documentStatus = const {};
    _kycLoaded = false;
    _loadAttempted = false;
    _errorMessage = null;
    _profileImage = null;
    vehicleCount = null;
    paymentMethodCount = null;
    _vehicles = const [];
    _isLoading = false;
    _isSaving = false;
    firstNameController.clear();
    lastNameController.clear();
    phoneController.clear();
    emailController.clear();
    dateOfBirthController.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    AppPreferences.sessionEnded.removeListener(_reset);
    firstNameController.dispose();
    lastNameController.dispose();
    phoneController.dispose();
    emailController.dispose();
    dateOfBirthController.dispose();
    super.dispose();
  }
}
