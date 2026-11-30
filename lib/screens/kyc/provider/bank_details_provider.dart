import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/ifsc_lookup_service.dart';
import '../../../core/services/shared_preferences.dart';
import '../../../core/utils/phone_number_utils.dart';

enum PayoutMethod { bank, upi }

/// Verification state of a saved payout account, from the backend's
/// `verificationStatus` (saving returns "pending"; POST
/// /payouts/account/verify starts the check).
class PayoutVerification {
  const PayoutVerification({
    required this.status,
    this.registeredName,
    this.nameMatch,
    this.reason,
  });

  /// Lower-case `verificationStatus`, e.g. pending, verified or failed.
  final String status;

  /// Name the bank or UPI app has on record, when the backend returns one.
  final String? registeredName;

  /// Whether [registeredName] matches the holder name entered (bank only;
  /// null when the backend does not say).
  final bool? nameMatch;

  /// Why the check failed, when the backend says.
  final String? reason;

  bool get verified => status == 'verified';
  bool get failed =>
      const {'failed', 'rejected', 'invalid', 'not_verified'}.contains(status);

  /// Neither verified nor failed yet.
  bool get pending => !verified && !failed;

  static String? _text(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty || text == 'null' ? null : text;
  }

  /// Reads a reply's data, or the saved account inside it.
  static PayoutVerification? fromData(Map<String, dynamic> data) {
    final account = data['account'] ?? data['payoutAccount'];
    final source = account is Map ? Map<String, dynamic>.from(account) : data;
    final status =
        _text(source['verificationStatus'])?.toLowerCase() ??
        (source['verified'] == true ? 'verified' : null);
    if (status == null) return null;
    final match = source['nameMatch'];
    return PayoutVerification(
      status: status,
      registeredName: _text(
        source['registeredName'] ??
            source['nameAtBank'] ??
            source['beneficiaryName'],
      ),
      nameMatch: match is bool ? match : null,
      reason: _text(
        source['failureReason'] ??
            source['verificationFailureReason'] ??
            source['reason'] ??
            source['remarks'],
      ),
    );
  }
}

class BankDetailsProvider extends ChangeNotifier {
  BankDetailsProvider({
    ApiService? apiService,
    IfscLookupService? ifscLookupService,
  }) : _apiService = apiService ?? ApiService(),
       _ifscLookup = ifscLookupService ?? IfscLookupService() {
    AppPreferences.sessionEnded.addListener(_reset);
  }

  /// Forgets the signed-out account, so the next one starts empty.
  void _reset() {
    // First: the form below fills the UPI phone from it, and a change OTP
    // must never go to the old number.
    _loginPhone = '';
    _kycName = '';
    _lastSavedId = null;
    _chequePhoto = null;
    _isLoading = false;
    _isVerifying = false;
    _isCheckingIfsc = false;
    _clearAccount();
    _errorMessage = null;
    notifyListeners();
  }

  final ApiService _apiService;
  final IfscLookupService _ifscLookup;
  final accountHolderNameController = TextEditingController();
  final bankAccountNumberController = TextEditingController();

  /// Typed twice so a mistyped number is caught; never sent.
  final confirmAccountNumberController = TextEditingController();
  final ifscController = TextEditingController();
  final upiIdController = TextEditingController();
  final mobileNumberController = TextEditingController();

  PayoutMethod _method = PayoutMethod.bank;
  bool _isLoading = false;
  bool _hasAccount = false;
  List<Map<String, dynamic>> _accounts = const [];
  String? _errorMessage;

  PayoutMethod get method => _method;
  bool get isLoading => _isLoading;
  bool get hasAccount => _hasAccount;

  /// The login phone (10 digits): a UPI ID's registered phone, read-only.
  String _loginPhone = '';
  String get loginPhone => _loginPhone;

  /// Reads the login phone saved at sign-in and fills the UPI phone with it.
  /// Never blocks loading the account: without a saved user the phone is
  /// typed as before.
  Future<void> loadLoginPhone() async {
    final Map<String, dynamic>? user;
    try {
      user = await AppPreferences.getUser();
    } catch (_) {
      return;
    }
    final phone = PhoneNumberUtils.localDigits(
      user?['phone']?.toString() ?? user?['mobileNumber']?.toString() ?? '',
    );
    if (phone.isEmpty) return;
    _loginPhone = phone;
    if (mobileNumberController.text.trim().isEmpty) {
      mobileNumberController.text = phone;
      notifyListeners();
    }
  }

  /// The KYC name the bank account holder name must match (empty: not
  /// checked, e.g. before the profile has loaded).
  String _kycName = '';
  String get kycName => _kycName;
  void setKycName(String name) => _kycName = name.trim();

  /// Whether a bank's holder name is the KYC name, ignoring case,
  /// punctuation, word order and initials ("R. Kumar" = "Rahul Kumar").
  /// Penny-drop verification makes the final check against the bank.
  static bool namesMatch(String holder, String kyc) {
    List<String> words(String name) => name
        .toLowerCase()
        .replaceAll(RegExp('[^a-z ]'), ' ')
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    final a = words(holder);
    final b = words(kyc);
    if (a.isEmpty || b.isEmpty) return false;
    final (shorter, longer) = a.length <= b.length ? (a, b) : (b, a);
    final remaining = [...longer];
    for (final word in shorter) {
      final index = remaining.indexWhere(
        (other) =>
            other == word ||
            (word.length == 1 && other.startsWith(word)) ||
            (other.length == 1 && word.startsWith(other)),
      );
      if (index < 0) return false;
      remaining.removeAt(index);
    }
    // Initials alone do not identify anyone.
    return shorter.any((word) => word.length > 1);
  }

  List<Map<String, dynamic>> get accounts => List.unmodifiable(_accounts);
  String? get errorMessage => _errorMessage;

  // --- Validation. Each check returns a translation key (taking the field
  // label as `{}`), or null when valid.

  /// Name as printed on the passbook: letters, spaces and `. ' -`, with at
  /// least two letters and no doubled punctuation.
  static String? accountHolderNameErrorFor(String value) {
    final name = value.trim();
    if (name.isEmpty) return 'required_field_message';
    if (name.length < 2 ||
        name.length > 50 ||
        !RegExp(r"^[A-Za-z][A-Za-z .'\-]*$").hasMatch(name) ||
        RegExp(r"[.'\-]{2}").hasMatch(name) ||
        RegExp('[A-Za-z]').allMatches(name).length < 2) {
      return 'invalid_account_holder_name';
    }
    return null;
  }

  /// Indian bank account numbers are 9 to 18 digits (the length varies by
  /// bank); one digit repeated, e.g. 000000000 or 111111111, is not one.
  static String? accountNumberErrorFor(String value) {
    final number = value.trim();
    if (number.isEmpty) return 'required_field_message';
    if (!RegExp(r'^[0-9]{9,18}$').hasMatch(number) ||
        RegExp(r'^([0-9])\1+$').hasMatch(number)) {
      return 'invalid_account_number';
    }
    return null;
  }

  static String normalizeIfsc(String value) =>
      value.replaceAll(RegExp(r'\s'), '').toUpperCase();

  /// RBI IFSC: 4-letter bank code, a 0, then a 6-character branch code.
  static String? ifscErrorFor(String value) {
    final ifsc = normalizeIfsc(value);
    if (ifsc.isEmpty) return 'required_field_message';
    return RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(ifsc)
        ? null
        : 'invalid_ifsc';
  }

  /// UPI ID (VPA): a user name, `@`, and the bank/app's handle, e.g.
  /// name@okaxis. The user name neither ends in punctuation nor has "..".
  static String? upiIdErrorFor(String value) {
    final upi = value.trim();
    if (upi.isEmpty) return 'required_field_message';
    return upi.length >= 6 &&
            upi.length <= 256 &&
            !upi.contains('..') &&
            RegExp(
              r'^[A-Za-z0-9][A-Za-z0-9._\-]{0,254}[A-Za-z0-9]'
              r'@[A-Za-z][A-Za-z0-9]{1,63}$',
            ).hasMatch(upi)
        ? null
        : 'invalid_upi_id';
  }

  /// Errors for the selected method, keyed by field label, in screen order.
  Map<String, String?> get fieldErrors => _method == PayoutMethod.bank
      ? {
          'account_holder_name':
              accountHolderNameErrorFor(accountHolderNameController.text) ??
              (_kycName.isNotEmpty &&
                      !namesMatch(accountHolderNameController.text, _kycName)
                  ? 'account_holder_kyc_mismatch'
                  : null),
          'account_no': accountNumberErrorFor(bankAccountNumberController.text),
          'confirm_account_no':
              confirmAccountNumberController.text.trim().isEmpty
              ? 'required_field_message'
              : confirmAccountNumberController.text.trim() !=
                    bankAccountNumberController.text.trim()
              ? 'account_number_mismatch'
              : null,
          'ifsc_code':
              ifscErrorFor(ifscController.text) ??
              (_ifscNotFound ? 'ifsc_not_found' : null),
        }
      : {
          // Optional; checked only when entered.
          'upi_registered_phone':
              mobileNumberController.text.trim().isEmpty ||
                  PhoneNumberUtils.isValidIndianMobile(
                    mobileNumberController.text,
                  )
              ? null
              : 'invalid_phone',
          'upi_id': upiIdErrorFor(upiIdController.text),
        };

  /// First problem as `(error key, field label)`, or null when all valid.
  (String, String)? get firstError {
    for (final entry in fieldErrors.entries) {
      if (entry.value != null) return (entry.value!, entry.key);
    }
    return null;
  }

  // --- Account verification: the account is saved first (the backend
  // marks it pending), then POST /payouts/account/verify, with no body,
  // checks the saved account.

  PayoutVerification? _verification;
  String? _verifiedFor;
  bool _isVerifying = false;
  String? _verifyError;

  /// The entry saved in this session, so it is not saved twice.
  String? _savedEntry;

  /// What was saved or verified; a different entry needs it again.
  String get _currentEntry => _method == PayoutMethod.bank
      ? [
          'bank',
          accountHolderNameController.text.trim().toLowerCase(),
          bankAccountNumberController.text.trim(),
          normalizeIfsc(ifscController.text),
        ].join('|')
      : 'upi|${upiIdController.text.trim().toLowerCase()}';

  /// The verification state of exactly what is entered now, if any.
  PayoutVerification? get verification =>
      _verifiedFor == _currentEntry ? _verification : null;

  /// Verified entries are locked; unlock with [clearVerification]. Pending
  /// ones stay editable: an edit is a new entry, saved and verified again.
  bool get isVerifiedLocked => verification?.verified == true;

  bool get isVerifying => _isVerifying;

  /// Translation key, or the API's own message, for the last failure.
  String? get verifyError => _verifyError;

  static String _verifyErrorFor(ApiException error) {
    final message = error.message.trim();
    return switch (error.statusCode) {
      400 || 422 when message.isNotEmpty => message,
      400 || 422 => 'payout_verify_not_found',
      503 => 'payout_verify_provider_down',
      _ => 'payout_verify_failed',
    };
  }

  /// Saves the entered account if needed, then starts its verification.
  /// Format errors are reported first, without calling the backend.
  Future<PayoutVerification?> verify() async {
    if (_isVerifying) return null;
    _verifyError = null;
    if (firstError != null) {
      notifyListeners();
      return null;
    }
    final entry = _currentEntry;
    if (!await submit()) {
      _verifyError = _errorMessage ?? 'payout_verify_failed';
      notifyListeners();
      return null;
    }
    _isVerifying = true;
    notifyListeners();
    try {
      final response = await _apiService.post(
        ApiEndpoints.verifyPayoutAccount,
        // The account just saved.
        {'accountId': ?_lastSavedId},
        requiresAuth: true,
      );
      final data = response is Map ? response['data'] : null;
      if (response is! Map || response['status'] == false) {
        throw ApiException(statusCode: 400, message: '');
      }
      // A reply without a status means the check has started.
      _verification =
          (data is Map
              ? PayoutVerification.fromData(Map<String, dynamic>.from(data))
              : null) ??
          const PayoutVerification(status: 'pending');
      _verifiedFor = entry;
      if (_verification!.failed) _verifyError = 'payout_verify_not_found';
      return _verification;
    } on ApiException catch (error) {
      _verifyError = _verifyErrorFor(error);
      return null;
    } catch (_) {
      _verifyError = 'payout_verify_failed';
      return null;
    } finally {
      _isVerifying = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Starts verification of an already saved account, e.g. from the saved
  /// list, then reloads the list so its status badge is current. The
  /// endpoint takes no body: the backend checks the saved account.
  /// The id of the account saved last (POST reply), to verify it.
  String? _lastSavedId;
  String? get lastSavedId => _lastSavedId;

  /// The account's id, whichever name the backend uses.
  static String? accountIdOf(Map<String, dynamic> account) {
    final id = account['id'] ?? account['_id'] ?? account['accountId'];
    final text = id?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  /// Verifies a saved account; with several, [accountId] says which.
  Future<PayoutVerification?> verifySavedAccount({String? accountId}) async {
    if (_isVerifying) return null;
    _isVerifying = true;
    _verifyError = null;
    notifyListeners();
    PayoutVerification? state;
    try {
      final response = await _apiService.post(
        ApiEndpoints.verifyPayoutAccount,
        {'accountId': ?accountId},
        requiresAuth: true,
      );
      final data = response is Map ? response['data'] : null;
      if (response is! Map || response['status'] == false) {
        throw ApiException(statusCode: 400, message: '');
      }
      state =
          (data is Map
              ? PayoutVerification.fromData(Map<String, dynamic>.from(data))
              : null) ??
          const PayoutVerification(status: 'pending');
      if (state.failed) _verifyError = 'payout_verify_not_found';
    } on ApiException catch (error) {
      _verifyError = _verifyErrorFor(error);
    } catch (_) {
      _verifyError = 'payout_verify_failed';
    } finally {
      _isVerifying = false;
      if (!_disposed) notifyListeners();
    }
    if (state != null && !_disposed) await loadAccount();
    return state;
  }

  /// Re-reads the saved account (GET /payouts/account) for a pending check.
  Future<PayoutVerification?> refreshVerification() async {
    final entry = _currentEntry;
    if (_isVerifying || _verifiedFor != entry) return verification;
    _isVerifying = true;
    _verifyError = null;
    notifyListeners();
    try {
      final response = await _apiService.get(
        ApiEndpoints.payoutAccount,
        requiresAuth: true,
      );
      final account = _matchingAccount(_accountList(response));
      final state = account == null
          ? null
          : PayoutVerification.fromData(account);
      if (state != null) _verification = state;
      if (state?.failed == true) _verifyError = 'payout_verify_not_found';
      return verification;
    } on ApiException catch (error) {
      _verifyError = _verifyErrorFor(error);
      return null;
    } catch (_) {
      _verifyError = 'payout_verify_failed';
      return null;
    } finally {
      _isVerifying = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// The saved account for what is entered; account numbers may come back
  /// masked, so a bank account matches on IFSC and the last four digits.
  Map<String, dynamic>? _matchingAccount(List<Map<String, dynamic>> accounts) {
    String last4(dynamic value) {
      final digits = value?.toString().replaceAll(RegExp(r'\D'), '') ?? '';
      return digits.length < 4 ? digits : digits.substring(digits.length - 4);
    }

    for (final account in accounts.reversed) {
      final upi = account['method']?.toString().toLowerCase() == 'upi';
      if (_method == PayoutMethod.upi
          ? upi &&
                account['upiId']?.toString().toLowerCase() ==
                    upiIdController.text.trim().toLowerCase()
          : !upi &&
                normalizeIfsc(account['ifsc']?.toString() ?? '') ==
                    normalizeIfsc(ifscController.text) &&
                last4(account['bankAccountNumber']) ==
                    last4(bankAccountNumberController.text)) {
        return account;
      }
    }
    return accounts.length == 1 ? accounts.single : null;
  }

  /// Unlocks the fields to change the entry; a changed entry is saved and
  /// verified again.
  void clearVerification() {
    _verification = null;
    _verifiedFor = null;
    _verifyError = null;
    notifyListeners();
  }

  void _resetVerification() {
    _verification = null;
    _verifiedFor = null;
    _verifyError = null;
    _savedEntry = null;
  }

  // --- IFSC lookup.

  IfscDetails? _ifscDetails;
  bool _isCheckingIfsc = false;
  bool _ifscNotFound = false;
  String? _ifscCheckedFor;

  /// Bank and branch for the IFSC currently entered.
  IfscDetails? get ifscDetails => _ifscDetails;
  bool get isCheckingIfsc => _isCheckingIfsc;

  /// Call on each IFSC edit: looks up a well-formed code once. Only a code
  /// the directory does not know blocks saving; an unreachable directory
  /// does not, since the backend verifies the account anyway.
  Future<void> onIfscChanged(String value) async {
    final ifsc = normalizeIfsc(value);
    if (ifsc == _ifscCheckedFor) return;
    _ifscCheckedFor = null;
    _ifscDetails = null;
    _ifscNotFound = false;
    if (ifscErrorFor(ifsc) != null) {
      notifyListeners();
      return;
    }
    _ifscCheckedFor = ifsc;
    _isCheckingIfsc = true;
    notifyListeners();
    try {
      final details = await _ifscLookup.lookup(ifsc);
      if (_ifscCheckedFor == ifsc) _ifscDetails = details;
    } on IfscNotFoundException {
      if (_ifscCheckedFor == ifsc) _ifscNotFound = true;
    } catch (_) {
      // Directory unreachable: allow saving; try again on the next edit.
      if (_ifscCheckedFor == ifsc) _ifscCheckedFor = null;
    } finally {
      if (!_disposed) {
        _isCheckingIfsc = false;
        notifyListeners();
      }
    }
  }

  void _clearIfscLookup() {
    _resetVerification();
    _ifscDetails = null;
    _ifscNotFound = false;
    _ifscCheckedFor = null;
  }

  // --- Optional cancelled cheque / passbook photo of the bank account.

  XFile? _chequePhoto;
  XFile? get chequePhoto => _chequePhoto;

  void setChequePhoto(XFile? photo) {
    _chequePhoto = photo;
    notifyListeners();
  }

  /// Uploads the cheque photo for the saved account. The route is not
  /// deployed yet, so a failure does not fail the save; the photo stays
  /// picked for the next save.
  Future<bool> uploadChequePhoto() async {
    final photo = _chequePhoto;
    if (photo == null) return true;
    try {
      final response = await _apiService.multipartPost(
        ApiEndpoints.payoutAccountCheque,
        fields: const {},
        files: {'file': photo.path},
        requiresAuth: true,
      );
      if (response is Map && response['status'] == false) return false;
      _chequePhoto = null;
      return true;
    } catch (_) {
      return false;
    }
  }

  // --- DP-20: a saved payout account changes only after an OTP to the
  // login phone, and not while a settlement is being paid out to it.

  /// Payout states that mean money is still on its way to the account.
  static const _settlingStates = {
    'pending',
    'processing',
    'initiated',
    'in_progress',
    'queued',
  };

  static bool _hasSettlement(dynamic data, [int depth = 0]) {
    if (depth > 4) return false;
    if (data is List)
      return data.any((item) => _hasSettlement(item, depth + 1));
    if (data is! Map) return false;
    final status =
        (data['payoutStatus'] ?? data['settlementStatus'] ?? data['status'])
            ?.toString()
            .toLowerCase();
    if (status != null && _settlingStates.contains(status)) return true;
    return data.values.any(
      (value) =>
          (value is Map || value is List) && _hasSettlement(value, depth + 1),
    );
  }

  /// Whether a payout is being settled now (GET /payouts/me). An
  /// unreadable reply does not block: the backend checks again on save.
  Future<bool> isSettlementInProgress() async {
    try {
      final response = await _apiService.get(
        ApiEndpoints.payouts,
        requiresAuth: true,
      );
      return _hasSettlement(response is Map ? response['data'] : null);
    } catch (_) {
      return false;
    }
  }

  /// Sends the change OTP to the login phone. Returns a translation key or
  /// the API's message on failure, else null.
  Future<String?> requestChangeOtp() async {
    if (_loginPhone.isEmpty) await loadLoginPhone();
    if (_loginPhone.isEmpty) return 'payout_change_otp_no_phone';
    try {
      final response = await _apiService.post(ApiEndpoints.requestOtp, {
        'phone': PhoneNumberUtils.toApi(_loginPhone),
      });
      if (response is Map && response['status'] == false) {
        return response['message']?.toString() ?? 'payout_change_otp_failed';
      }
      return null;
    } on ApiException catch (error) {
      return error.message.isEmpty ? 'payout_change_otp_failed' : error.message;
    } catch (_) {
      return 'payout_change_otp_failed';
    }
  }

  /// Checks the change OTP. The backend verifies it as a login and returns
  /// fresh tokens, which are saved so the session continues on them.
  Future<String?> verifyChangeOtp(String otp) async {
    try {
      final response = await _apiService.post(ApiEndpoints.verifyOtp, {
        'phone': PhoneNumberUtils.toApi(_loginPhone),
        'otp': otp.trim(),
        // A driver login needs this installation's ID.
        'deviceId': await AppPreferences.getOrCreateInstallationId(),
      });
      final data = response is Map ? response['data'] : null;
      if (response is! Map || response['status'] != true || data is! Map) {
        return response is Map
            ? response['message']?.toString() ?? 'payout_change_otp_failed'
            : 'payout_change_otp_failed';
      }
      final access = data['accessToken']?.toString() ?? '';
      final refresh = data['refreshToken']?.toString() ?? '';
      if (access.isNotEmpty && refresh.isNotEmpty) {
        final user = data['user'];
        await AppPreferences.saveSession(
          accessToken: access,
          refreshToken: refresh,
          user: user is Map ? Map<String, dynamic>.from(user) : null,
        );
      }
      return null;
    } on ApiException catch (error) {
      return error.message.isEmpty ? 'payout_change_otp_failed' : error.message;
    } catch (_) {
      return 'payout_change_otp_failed';
    }
  }

  /// Opens a saved account for editing: the name and IFSC are kept, the
  /// account number (masked by the server) is typed again.
  void editAccount(Map<String, dynamic> data) {
    selectAccount(data, notify: false);
    bankAccountNumberController.clear();
    confirmAccountNumberController.clear();
    _chequePhoto = null;
    _errorMessage = null;
    onIfscChanged(ifscController.text);
    notifyListeners();
  }

  bool _disposed = false;

  void setMethod(PayoutMethod value) {
    _method = value;
    notifyListeners();
  }

  void resetForm() {
    accountHolderNameController.clear();
    bankAccountNumberController.clear();
    confirmAccountNumberController.clear();
    _clearIfscLookup();
    ifscController.clear();
    upiIdController.clear();
    mobileNumberController.text = _loginPhone;
    _method = PayoutMethod.bank;
    _errorMessage = null;
    notifyListeners();
  }

  bool get isValid => firstError == null;

  /// Saves the entered account (POST /payouts/account). An entry already
  /// saved in this session, e.g. by [verify], is not saved twice.
  Future<bool> submit() async {
    final entry = _currentEntry;
    if (_savedEntry == entry) return true;
    _setLoading(true);
    _errorMessage = null;
    try {
      final response = await _apiService.post(
        ApiEndpoints.payoutAccount,
        _body,
        requiresAuth: true,
      );
      _validate(response);
      _hasAccount = true;
      _savedEntry = entry;
      // Saving reports verificationStatus "pending"; keep any final state.
      final data = response is Map ? response['data'] : null;
      final state = data is Map
          ? PayoutVerification.fromData(Map<String, dynamic>.from(data))
          : null;
      _lastSavedId = data is Map
          ? accountIdOf(Map<String, dynamic>.from(data))
          : null;
      if (state != null && !state.pending) {
        _verification = state;
        _verifiedFor = entry;
      }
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

  /// The account as the backend takes it, for saving and verifying.
  Map<String, dynamic> get _body => _method == PayoutMethod.bank
      ? <String, dynamic>{
          'method': 'bank',
          'accountHolderName': accountHolderNameController.text
              .trim()
              .replaceAll(RegExp(r'\s+'), ' '),
          'bankAccountNumber': bankAccountNumberController.text.trim(),
          'ifsc': normalizeIfsc(ifscController.text),
        }
      : <String, dynamic>{
          'method': 'upi',
          // UPI IDs are case-insensitive.
          'upiId': upiIdController.text.trim().toLowerCase(),
          // Optional for the backend.
          if (mobileNumberController.text.trim().isNotEmpty)
            'mobileNumber': PhoneNumberUtils.toApi(mobileNumberController.text),
        };

  /// Saved accounts from GET /payouts/account: a list, or one account.
  static List<Map<String, dynamic>> _accountList(dynamic response) {
    final rawData = response is Map ? response['data'] : null;
    final listSource = rawData is List
        ? rawData
        : rawData is Map && rawData['accounts'] is List
        ? rawData['accounts'] as List
        : rawData is Map && rawData['items'] is List
        ? rawData['items'] as List
        : null;
    if (listSource != null) {
      return listSource
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    final container = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : <String, dynamic>{};
    final nested =
        container['account'] ??
        container['payoutAccount'] ??
        container['bankAccount'] ??
        container['bankDetails'];
    final data = nested is Map ? Map<String, dynamic>.from(nested) : container;
    return data.isEmpty ? const [] : [data];
  }

  Future<void> loadAccount() async {
    // Alongside, not first: it fills the UPI phone only if still empty.
    unawaited(loadLoginPhone());
    _setLoading(true);
    _errorMessage = null;
    final session = AppPreferences.sessionEnded.value;
    try {
      final response = await _apiService.get(
        ApiEndpoints.payoutAccount,
        requiresAuth: true,
      );
      // Logged out while loading: this is the old account's payout.
      if (session != AppPreferences.sessionEnded.value) return;
      _accounts = _accountList(response);
      if (_accounts.isEmpty) {
        _clearAccount();
      } else {
        selectAccount(_accounts.first, notify: false);
      }
    } on ApiException catch (error) {
      if (error.statusCode == 404) {
        _clearAccount();
      } else {
        _errorMessage = error.message;
      }
    } catch (_) {
      _errorMessage = 'Unable to load payout account';
    } finally {
      _setLoading(false);
    }
  }

  void startAddingAccount() {
    accountHolderNameController.clear();
    bankAccountNumberController.clear();
    confirmAccountNumberController.clear();
    _clearIfscLookup();
    ifscController.clear();
    upiIdController.clear();
    mobileNumberController.text = _loginPhone;
    _method = PayoutMethod.bank;
    _errorMessage = null;
    _chequePhoto = null;
    notifyListeners();
  }

  void selectAccount(Map<String, dynamic> data, {bool notify = true}) {
    _method = data['method']?.toString().toLowerCase() == 'upi'
        ? PayoutMethod.upi
        : PayoutMethod.bank;
    accountHolderNameController.text =
        data['accountHolderName']?.toString() ?? '';
    bankAccountNumberController.text =
        data['bankAccountNumber']?.toString() ?? '';
    _clearIfscLookup();
    ifscController.text = data['ifsc']?.toString() ?? '';
    upiIdController.text = data['upiId']?.toString() ?? '';
    final savedPhone = PhoneNumberUtils.localDigits(
      data['mobileNumber']?.toString() ?? '',
    );
    mobileNumberController.text = savedPhone.isEmpty ? _loginPhone : savedPhone;
    _hasAccount = true;
    if (notify) notifyListeners();
  }

  /// Makes [account] the primary payout method (weekly settlement goes to
  /// it). On success the saved accounts are marked locally too.
  Future<bool> setPrimary(Map<String, dynamic> account) async {
    _setLoading(true);
    _errorMessage = null;
    final method = account['method']?.toString().toLowerCase() == 'upi'
        ? 'upi'
        : 'bank';
    final id = accountIdOf(account);
    try {
      final response = await _apiService.patch(
        ApiEndpoints.payoutAccountPrimary,
        {'method': method, 'accountId': ?id},
        requiresAuth: true,
      );
      _validate(response);
      _accounts = [
        for (final item in _accounts)
          {
            ...item,
            'isPrimary': identical(item, account),
            'primary': identical(item, account),
          },
      ];
      return true;
    } on ApiException catch (error) {
      _errorMessage = error.message;
      return false;
    } catch (_) {
      _errorMessage = 'Unable to set primary payout';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Future<bool> deleteAccount() async {
    _setLoading(true);
    _errorMessage = null;
    try {
      await _apiService.delete(ApiEndpoints.payoutAccount, requiresAuth: true);
      _clearAccount();
      return true;
    } on ApiException catch (error) {
      _errorMessage = error.message;
      return false;
    } catch (_) {
      _errorMessage = 'Unable to delete payout account';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  void _clearAccount() {
    accountHolderNameController.clear();
    bankAccountNumberController.clear();
    confirmAccountNumberController.clear();
    _clearIfscLookup();
    ifscController.clear();
    upiIdController.clear();
    mobileNumberController.text = _loginPhone;
    _method = PayoutMethod.bank;
    _hasAccount = false;
    _accounts = const [];
  }

  void _validate(dynamic response) {
    if (response is! Map || response['status'] != true) {
      throw ApiException(
        statusCode: 0,
        message: response is Map
            ? (response['message']?.toString() ??
                  'Unable to save payout account')
            : 'Invalid server response',
      );
    }
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    AppPreferences.sessionEnded.removeListener(_reset);
    accountHolderNameController.dispose();
    bankAccountNumberController.dispose();
    confirmAccountNumberController.dispose();
    ifscController.dispose();
    upiIdController.dispose();
    mobileNumberController.dispose();
    super.dispose();
  }
}
