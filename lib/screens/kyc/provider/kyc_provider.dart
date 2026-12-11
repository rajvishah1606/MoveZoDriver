import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/shared_preferences.dart';
import '../../../core/services/surepass_kyc_service.dart';
import '../../../core/utils/indian_state_codes.dart';
import '../../../core/utils/phone_number_utils.dart';
import '../../../core/utils/image_url_utils.dart';

/// A KYC document's state from GET /users/me/kyc/digilocker/status
/// (`aadhaarVerificationStatus`, `panVerificationStatus`,
/// `drivingLicenceVerificationStatus`).
enum KycDocumentState {
  notStarted,

  /// digilocker_verified, surepass_verified or admin_verified.
  verified,

  /// Surepass couldn't verify the manual upload; an admin reviews it.
  reviewPending,

  /// The admin rejected the manual upload; it can be uploaded again.
  rejected;

  static KycDocumentState parse(dynamic value) =>
      switch (value?.toString().toLowerCase()) {
        'digilocker_verified' ||
        'surepass_verified' ||
        'admin_verified' => verified,
        'admin_review_pending' => reviewPending,
        'admin_rejected' => rejected,
        _ => notStarted,
      };

  /// [parse] for one document: Surepass verified (surepass_verified) is
  /// Verified for every document; admin_review_pending is Pending.
  static KycDocumentState parseFor(String type, dynamic value) => parse(value);
}

class KycProvider extends ChangeNotifier {
  KycProvider({ApiService? apiService})
    : _apiService = apiService ?? ApiService() {
    // The next account must not see this one's documents.
    AppPreferences.sessionEnded.addListener(resetForm);
  }

  final ApiService _apiService;

  final aadhaarNumberController = TextEditingController();

  /// Manual Aadhaar (aadhaar/manual/verify): the name and year of birth as
  /// on the card, sent with the e-Aadhaar PDF.
  final aadhaarNameController = TextEditingController();
  final aadhaarYobController = TextEditingController();

  /// Driving licence holder's date of birth, typed DD/MM/YYYY (sent as
  /// `dob`, YYYY-MM-DD, to driving-license/verify).
  final licenceDobController = TextEditingController();
  final panNumberController = TextEditingController();
  final drivingLicenceNumberController = TextEditingController();
  final drivingLicenceExpiryController = TextEditingController();
  final nextOfKinNameController = TextEditingController();
  final nextOfKinPhoneController = TextEditingController();

  XFile? _aadhaarFrontFile;
  XFile? _aadhaarBackFile;
  XFile? _drivingLicenceFile;
  bool _termsAccepted = false;
  bool _isLoading = false;
  String? _errorMessage;
  Map<String, dynamic> _existingKyc = const {};
  bool _hasExistingKyc = false;
  bool _aadhaarVerifiedByDigilocker = false;

  bool _disposed = false;
  bool _isVerifyingLicence = false;
  String? _licenceVerifiedFor;
  String? _licenceVerificationError;
  bool _isVerifyingPan = false;
  String? _panVerifiedFor;
  String? _panVerificationError;

  /// PAN and licence verified on an earlier visit, per the KYC status.
  bool _serverPanVerified = false;
  bool _serverLicenceVerified = false;

  /// The classes on the driver's licence (KYC `drivingLicenceTypes`), as
  /// picked in the form, e.g. {"LMV-TR", "MGV"}.
  Set<String> _licenceTypes = {};

  /// The licence classes of a verified licence were changed: the server
  /// reset its verification, so it is not done until verified again.
  bool _licenceNeedsReverify = false;

  /// Licence classes (COV) issued in India, offered in the KYC picker. A
  /// vehicle's `licenseType` must be one of the driver's verified classes.
  static const licenceClassOptions = [
    'MCWOG',
    'MCWG',
    'LMV',
    'LMV-NT',
    'LMV-TR',
    'MGV',
    'HMV',
    'HGV',
    'HPMV',
    'HTV',
    'TRANS',
  ];

  /// The classes to offer: [licenceClassOptions], any a vehicle type
  /// accepts ([extra]) and the ones already picked or saved.
  List<String> licenceClassChoices([Iterable<String> extra = const []]) => {
    ...licenceClassOptions,
    ...parseLicenceTypes(extra.toList()),
    ...savedLicenceTypes,
    ..._licenceTypes,
  }.toList();

  /// The picked licence classes, in a stable order.
  List<String> get selectedLicenceTypes => _licenceTypes.toList()..sort();

  /// The licence classes saved on the KYC record.
  List<String> get savedLicenceTypes => parseLicenceTypes(
    _existingKyc['drivingLicenceTypes'] ?? _existingKyc['drivingLicenseTypes'],
  );

  /// The licence classes were changed and need verifying again.
  bool get licenceNeedsReverify => _licenceNeedsReverify;

  /// The picked classes differ from the saved ones.
  bool get licenceTypesChanged =>
      !(_licenceTypes.length == savedLicenceTypes.length &&
          _licenceTypes.containsAll(savedLicenceTypes));

  /// At least one licence class is needed (translation key).
  String? get drivingLicenceTypesErrorKey =>
      _licenceTypes.isEmpty ? 'licence_types_required' : null;

  void toggleLicenceType(String type) {
    final code = type.trim().toUpperCase();
    if (code.isEmpty) return;
    _licenceTypes = {..._licenceTypes};
    if (!_licenceTypes.remove(code)) _licenceTypes.add(code);
    notifyListeners();
  }

  /// Back to the saved licence classes (e.g. an edit was cancelled).
  void resetLicenceTypes() {
    _licenceTypes = savedLicenceTypes.toSet();
    notifyListeners();
  }

  /// `drivingLicenceTypes` as the API takes it in multipart: a JSON array
  /// string, e.g. ["LMV-TR","MGV"].
  Map<String, String> get _licenceTypesField => {
    'drivingLicenceTypes': jsonEncode(selectedLicenceTypes),
  };

  /// The picked classes are now on the server.
  void _rememberSavedLicenceTypes() {
    _existingKyc = {
      ..._existingKyc,
      'drivingLicenceTypes': selectedLicenceTypes,
    }..remove('drivingLicenseTypes');
  }

  /// Licence classes from the API: a list, a JSON array string or a
  /// comma-separated string; trimmed, upper-case, without repeats.
  static List<String> parseLicenceTypes(dynamic value) {
    dynamic source = value;
    if (source is String) {
      final text = source.trim();
      if (text.startsWith('[')) {
        try {
          source = jsonDecode(text);
        } on FormatException {
          source = text.substring(
            1,
            text.endsWith(']') ? text.length - 1 : null,
          );
        }
      }
      if (source is String) source = source.split(',');
    }
    if (source is! List) return const [];
    return {
      for (final item in source)
        if (item?.toString().trim().replaceAll('"', '').toUpperCase()
            case final code? when code.isNotEmpty && code != 'NULL')
          code,
    }.toList();
  }

  XFile? get aadhaarFrontFile => _aadhaarFrontFile;
  XFile? get aadhaarBackFile => _aadhaarBackFile;
  XFile? get drivingLicenceFile => _drivingLicenceFile;
  bool get termsAccepted => _termsAccepted;
  bool get isLoading => _isLoading || _isVerifyingLicence || _isVerifyingPan;
  bool get isVerifyingLicence => _isVerifyingLicence;
  bool get isVerifyingPan => _isVerifyingPan;

  /// The entered licence was verified: now, or earlier (per the KYC status)
  /// and unchanged since it was saved.
  bool get isLicenceVerified {
    // Nothing typed: the saved licence.
    final licence = normalizeDrivingLicence(
      _savedOrTyped(
        'drivingLicenceNumber',
        drivingLicenceNumberController,
        typedFirst: true,
      ),
    );
    return licence.isNotEmpty &&
        !_licenceNeedsReverify &&
        (_licenceVerifiedFor == licence ||
            (_serverLicenceVerified &&
                licence ==
                    normalizeDrivingLicence(
                      _kycValue('drivingLicenceNumber'),
                    )));
  }

  /// The entered PAN was verified: now, or earlier and unchanged since.
  bool get isPanVerified {
    // Nothing typed: the saved PAN.
    final pan = normalizePan(
      _savedOrTyped('panNumber', panNumberController, typedFirst: true),
    );
    return pan.isNotEmpty &&
        (_panVerifiedFor == pan ||
            (_serverPanVerified &&
                pan == normalizePan(_kycValue('panNumber'))));
  }

  /// Translation key, or the API's own message for a rejected licence.
  String? get licenceVerificationError => _licenceVerificationError;

  /// Translation key, or the API's own message for a rejected PAN.
  String? get panVerificationError => _panVerificationError;
  String? get errorMessage => _errorMessage;
  bool get hasExistingKyc => _hasExistingKyc;
  bool get aadhaarVerifiedByDigilocker => _aadhaarVerifiedByDigilocker;

  String existingFileName(String key) {
    final value = _kycValue(key);
    if (value.isEmpty) return '';
    final uri = Uri.tryParse(value);
    return uri?.pathSegments.isNotEmpty == true
        ? uri!.pathSegments.last
        : value;
  }

  /// The saved photo's URL. The value may be a URL, a storage key or an
  /// object holding one ({key, url}), which [ImageUrlUtils] resolves.
  String existingFileUrl(String key) =>
      ImageUrlUtils.resolve(_rawKycValue(key));

  /// The saved Aadhaar number masked to its last 4 digits, or '' when the
  /// KYC record has none (DigiLocker keeps it on the server).
  String get maskedAadhaar {
    for (final key in const [
      'maskedAadhaar',
      'aadhaarMasked',
      'aadhaarNumber',
      'aadhaarLast4',
    ]) {
      final value = _kycValue(key);
      if (value.isEmpty) continue;
      // Already masked by the server, e.g. "XXXXXXXX1234": spaced in fours
      // like the card.
      if (RegExp('[xX*]').hasMatch(value)) {
        final compact = value.replaceAll(RegExp(r'\s'), '').toUpperCase();
        return compact.length == 12
            ? RegExp(
                '.{4}',
              ).allMatches(compact).map((match) => match.group(0)).join(' ')
            : value;
      }
      final digits = normalizeAadhaar(value);
      if (digits.length < 4) continue;
      return 'XXXX XXXX ${digits.substring(digits.length - 4)}';
    }
    return '';
  }

  bool _hasFile(XFile? picked, String key) =>
      picked != null || _kycValue(key).isNotEmpty;

  /// Manual KYC needs both Aadhaar photos, picked now or already saved.
  bool get hasAadhaarPhotos =>
      _hasFile(_aadhaarFrontFile, 'aadhaarFrontFile') &&
      _hasFile(_aadhaarBackFile, 'aadhaarBackFile');

  bool _stored(String type) => _storedDocuments[type]?.available == true;

  /// The document of [type] is stored, so it shows as an ID card.
  bool hasStoredDocument(String type) => _stored(type);

  /// Aadhaar is verified: by DigiLocker now, on an earlier visit (per the
  /// server), or its DigiLocker document is stored. Its fields are hidden.
  bool get isAadhaarDone =>
      !_awaitingAdmin('aadhaar') &&
      (_aadhaarVerifiedByDigilocker ||
          _serverAadhaarVerified ||
          (_stored('aadhaar') && _statusFlags['aadhaarVerified'] != false) ||
          documentState('aadhaar') == KycDocumentState.verified);

  /// The licence is verified now or earlier, or its document is stored; its
  /// photo, number and expiry are no longer asked for.
  bool get isLicenceDone =>
      !_licenceNeedsReverify &&
      !_awaitingAdmin('drivingLicence') &&
      (_licenceVerifiedFor != null ||
          _serverLicenceVerified ||
          (_stored('drivingLicence') &&
              _statusFlags['drivingLicenceVerified'] != false) ||
          documentState('drivingLicence') == KycDocumentState.verified);

  /// The PAN is verified now or earlier, or its document is stored.
  bool get isPanDone =>
      !_awaitingAdmin('pan') &&
      (_panVerifiedFor != null ||
          _serverPanVerified ||
          (_stored('pan') && _statusFlags['panVerified'] != false) ||
          documentState('pan') == KycDocumentState.verified);

  /// With an admin (or rejected): not verified, whatever else says so. A
  /// manual upload is stored for review before it is approved.
  bool _awaitingAdmin(String type) => const {
    KycDocumentState.reviewPending,
    KycDocumentState.rejected,
  }.contains(documentState(type));

  // --- Manual verification (v3): each document is uploaded on its own,
  // checked by Surepass, or stored for admin review when Surepass can't.

  /// From GET /users/me/kyc/digilocker/status.
  Map<String, KycDocumentState> _documentStates = const {};
  Map<String, String> _rejectionReasons = const {};

  /// From the KYC record, GET /users/me/kyc (`<type>VerificationStatus`).
  /// It is the record: when an admin approves a document
  /// (POST /admin/kyc/:driverId/documents/:type/approve) it says
  /// "admin_verified" here, so it wins over the DigiLocker status.
  Map<String, KycDocumentState> _recordStates = const {};
  Map<String, String> _recordReasons = const {};
  String? _uploadingType;

  /// Raw `<type>VerificationStatus` values seen, to know what DigiLocker
  /// verified.
  Map<String, String> _rawStatuses = const {};

  /// The driver already verified a document with DigiLocker (now or on an
  /// earlier visit): the rest must be uploaded manually.
  bool get usedDigilocker =>
      _aadhaarVerifiedByDigilocker ||
      _rawStatuses.values.contains('digilocker_verified');

  /// [type] is 'aadhaar', 'pan' or 'drivingLicence'.
  KycDocumentState documentState(String type) =>
      _recordStates[type] ??
      _documentStates[type] ??
      KycDocumentState.notStarted;

  /// Uploaded manually and waiting for an admin.
  bool isUnderReview(String type) =>
      documentState(type) == KycDocumentState.reviewPending;

  /// Why the admin rejected the upload, when the backend says.
  String? rejectionReason(String type) => _recordStates.containsKey(type)
      ? _recordReasons[type]
      : _rejectionReasons[type];

  /// A manual upload of [type] is being sent.
  bool isUploading(String type) => _uploadingType == type;

  /// Verified, or with an admin: nothing more to upload for it.
  bool isSubmitted(String type) =>
      switch (type) {
        'aadhaar' => isAadhaarDone,
        'pan' => isPanDone,
        _ => isLicenceDone,
      } ||
      isUnderReview(type);

  static const _statusFields = {
    'aadhaar': 'aadhaar',
    'pan': 'pan',
    'drivingLicence': 'drivingLicence',
  };

  /// Reads `<type>VerificationStatus` (and a rejection reason) where
  /// [data] has them, keeping the states it does not mention. [record]:
  /// [data] is the KYC record (GET /users/me/kyc).
  void _readDocumentStates(Map<String, dynamic> data, {bool record = false}) {
    final states = {...(record ? _recordStates : _documentStates)};
    final reasons = {...(record ? _recordReasons : _rejectionReasons)};
    for (final MapEntry(key: type, value: prefix) in _statusFields.entries) {
      final names = [
        prefix,
        if (prefix.contains('Licence')) prefix.replaceAll('Licence', 'License'),
      ];
      for (final name in names) {
        final value = data['${name}VerificationStatus'];
        if (value == null) continue;
        states[type] = KycDocumentState.parseFor(type, value);
        _rawStatuses = {
          ..._rawStatuses,
          '${record ? 'record' : 'status'}:$type': value
              .toString()
              .toLowerCase(),
        };
        final reason =
            (data['${name}RejectionReason'] ??
                    data['${name}RejectReason'] ??
                    data['${name}ReviewReason'])
                ?.toString()
                .trim();
        if (reason != null && reason.isNotEmpty && reason != 'null') {
          reasons[type] = reason;
        } else {
          reasons.remove(type);
        }
        break;
      }
    }
    if (record) {
      _recordStates = states;
      _recordReasons = reasons;
    } else {
      _documentStates = states;
      _rejectionReasons = reasons;
    }
  }

  /// Refreshes every document's state (GET /users/me/kyc/digilocker/status),
  /// e.g. after an admin review.
  Future<void> loadDocumentStatuses() async {
    try {
      final status = await kycService.status();
      if (_disposed) return;
      applyKycStatus(status);
    } catch (_) {
      // Keep the states already known.
    }
  }

  /// Checks a picked file before uploading: the e-Aadhaar PDF up to 10 MB;
  /// a PAN or licence photo (JPEG, PNG or WEBP) up to 1 MB. Returns a
  /// translation key, or null when fine.
  static String? manualFileErrorFor(String type, String name, int bytes) {
    final extension = name.split('.').last.toLowerCase();
    if (type == 'aadhaar') {
      if (extension != 'pdf') return 'kyc_file_pdf_only';
      return bytes > 10 * 1024 * 1024 ? 'kyc_file_too_large_10mb' : null;
    }
    if (!const {'jpg', 'jpeg', 'png', 'webp'}.contains(extension)) {
      return 'kyc_file_image_only';
    }
    return bytes > 1024 * 1024 ? 'kyc_file_too_large_1mb' : null;
  }

  /// Uploads a document for manual verification (multipart `document`):
  /// Aadhaar to aadhaar/manual/verify, PAN to pan/verify and the licence to
  /// driving-license/verify (their numbers are saved first). Returns the
  /// document's new state, or an error (translation key or the server's
  /// message).
  ///
  /// The number goes with the file: Aadhaar and licence as `id_number`
  /// (the licence also with [dob], YYYY-MM-DD), the PAN as `panNumber`.
  Future<({KycDocumentState? state, String? error})> uploadManualDocument(
    String type,
    String filePath, {
    String? dob,
  }) async {
    if (_uploadingType != null || _disposed) {
      return (state: null, error: null);
    }
    _uploadingType = type;
    notifyListeners();
    try {
      // Each number goes with its file in one request; a wrong one is not
      // sent.
      final numberError = switch (type) {
        'aadhaar' =>
          aadhaarNameErrorFor(aadhaarNameController.text) ??
              yobErrorFor(aadhaarYobController.text),
        'pan' => panErrorKey,
        _ =>
          drivingLicenceErrorKey ??
              drivingLicenceTypesErrorKey ??
              (dob == null || dob.isEmpty ? 'kyc_dob_required' : null),
      };
      if (numberError != null) return (state: null, error: numberError);
      // The licence classes are saved on the KYC first (changing them
      // resets the licence verification), then the licence is verified.
      if (type == 'drivingLicence' && licenceTypesChanged) {
        final saved = await _apiService.multipartPatch(
          ApiEndpoints.submitKyc,
          requiresAuth: true,
          fields: {
            'drivingLicenceNumber': normalizeDrivingLicence(
              drivingLicenceNumberController.text,
            ),
            ..._licenceTypesField,
          },
          files: const {},
        );
        _validateResponse(saved);
        _hasExistingKyc = true;
        _rememberSavedLicenceTypes();
      }
      final dynamic response;
      try {
        response = await _apiService.multipartPost(
          switch (type) {
            'aadhaar' => ApiEndpoints.verifyAadhaarManual,
            'pan' => ApiEndpoints.verifyPan,
            _ => ApiEndpoints.verifyDrivingLicense,
          },
          requiresAuth: true,
          // POST pan/verify: multipart `panNumber` + `document`. Surepass
          // checks the number; the document is kept for admin review.
          fields: switch (type) {
            // aadhaar/manual/verify: document + yob + fullName.
            'aadhaar' => {
              'yob': aadhaarYobController.text.trim(),
              'fullName': normalizeName(aadhaarNameController.text),
            },
            'pan' => {'panNumber': normalizePan(panNumberController.text)},
            // driving-license/verify: id_number + dob (YYYY-MM-DD).
            _ => {
              'id_number': normalizeDrivingLicence(
                drivingLicenceNumberController.text,
              ),
              'dob': dob!,
            },
          },
          files: {'document': filePath},
        );
        // A 2xx reply is the result (the PAN reply has `data` and `meta`
        // only, no `status`); only an explicit `status: false` fails.
        if (response is! Map || response['status'] == false) {
          _validateResponse(response);
        }
      } on ApiException catch (error) {
        // A manual upload is approved by an admin, so a failed or unavailable
        // Surepass check is not the driver's problem: send the document for
        // review instead of showing the verification error. Only a signed-out
        // session still surfaces, as nothing could be sent.
        if (error.statusCode == 401 || error.statusCode == 403) rethrow;
        final review = await _sendForAdminReview(type, filePath);
        // Not with an admin either: for a request the server turned down
        // (4xx, e.g. the PAN didn't match) its own reason, not just "upload
        // failed". An outage (5xx, Surepass down) stays generic.
        final message = error.message.trim();
        if (review.state == null &&
            error.statusCode >= 400 &&
            error.statusCode < 500 &&
            message.isNotEmpty &&
            message != 'KYC submission failed') {
          return (state: null, error: message);
        }
        return review;
      }
      final raw = (response as Map)['data'];
      final data = raw is Map ? Map<String, dynamic>.from(raw) : const {};
      var state = KycDocumentState.parseFor(type, data['verificationStatus']);
      final verifiedFlag = switch (type) {
        'aadhaar' => data['aadhaarVerified'],
        'pan' => data['panVerified'],
        _ => data['drivingLicenceVerified'] ?? data['verified'],
      };
      if (state == KycDocumentState.notStarted) {
        state = verifiedFlag == true
            ? KycDocumentState.verified
            : data['documentStored'] == true
            ? KycDocumentState.reviewPending
            : KycDocumentState.notStarted;
      }
      // Newer than the loaded record until it is read again.
      _documentStates = {..._documentStates, type: state};
      _rejectionReasons = {..._rejectionReasons}..remove(type);
      _recordStates = {..._recordStates, type: state};
      _recordReasons = {..._recordReasons}..remove(type);
      if (type == 'drivingLicence' &&
          (state == KycDocumentState.verified ||
              state == KycDocumentState.reviewPending)) {
        _licenceNeedsReverify = false;
      }
      if (state == KycDocumentState.verified) {
        switch (type) {
          case 'aadhaar':
            _serverAadhaarVerified = true;
          case 'pan':
            _panVerifiedFor = normalizePan(panNumberController.text);
          default:
            _licenceVerifiedFor = normalizeDrivingLicence(
              drivingLicenceNumberController.text,
            );
            final expiry = _parseDate(
              data['drivingLicenceExpiryDate']?.toString() ?? '',
            );
            if (expiry != null) {
              drivingLicenceExpiryController.text = DateFormat(
                'dd/MM/yyyy',
              ).format(expiry);
            }
        }
      }
      // The status endpoint is the record; a verified document may now be
      // stored and show as an ID card.
      unawaited(loadStoredDocuments());
      if (state == KycDocumentState.notStarted) await loadDocumentStatuses();
      return (state: documentState(type), error: null);
    } on ApiException catch (error) {
      final message = error.message.trim();
      return (
        state: null,
        error: message.isEmpty ? 'kyc_upload_failed' : message,
      );
    } catch (_) {
      return (state: null, error: 'kyc_upload_failed');
    } finally {
      _uploadingType = null;
      if (!_disposed) notifyListeners();
    }
  }

  /// Fallback when the automatic (Surepass) check of a manual upload fails:
  /// the document goes to admin review without showing the check's error.
  ///
  /// The licence photo is saved on the KYC record (`drivingLicenceFile`) so
  /// the admin has it whatever the verify endpoint kept. For PAN and Aadhaar
  /// the server's KYC status decides: when it holds the document for review
  /// it shows as pending; otherwise the upload is reported as failed (a
  /// generic message, never the Surepass one) so the driver can retry.
  Future<({KycDocumentState? state, String? error})> _sendForAdminReview(
    String type,
    String filePath,
  ) async {
    if (type == 'drivingLicence') {
      try {
        final response = await _apiService.multipartPatch(
          ApiEndpoints.submitKyc,
          requiresAuth: true,
          fields: {
            'drivingLicenceNumber': normalizeDrivingLicence(
              drivingLicenceNumberController.text,
            ),
            ..._licenceTypesField,
          },
          files: {'drivingLicenceFile': filePath},
        );
        _validateResponse(response);
        _rememberSavedLicenceTypes();
      } on ApiException catch (error) {
        if (error.statusCode == 401 || error.statusCode == 403) rethrow;
        return (state: null, error: 'kyc_upload_failed');
      }
      _hasExistingKyc = true;
      _licenceNeedsReverify = false;
      _markReviewPending(type);
      unawaited(loadStoredDocuments());
      return (state: KycDocumentState.reviewPending, error: null);
    }

    await loadDocumentStatuses();
    final state = documentState(type);
    if (state == KycDocumentState.reviewPending ||
        state == KycDocumentState.verified) {
      return (state: state, error: null);
    }
    return (state: null, error: 'kyc_upload_failed');
  }

  void _markReviewPending(String type) {
    const state = KycDocumentState.reviewPending;
    _documentStates = {..._documentStates, type: state};
    _rejectionReasons = {..._rejectionReasons}..remove(type);
    _recordStates = {..._recordStates, type: state};
    _recordReasons = {..._recordReasons}..remove(type);
  }

  /// Both tabs need the licence photo, picked now or already saved, until
  /// the licence is verified.
  String? get drivingLicencePhotoErrorKey =>
      isLicenceDone || _hasFile(_drivingLicenceFile, 'drivingLicenceFile')
      ? null
      : 'driving_licence_photo_required';

  /// Manual Aadhaar number; not needed once Aadhaar is verified.
  String? get aadhaarNumberErrorKey => isAadhaarDone
      ? null
      : aadhaarNumberErrorFor(aadhaarNumberController.text);

  /// Aadhaar comes from DigiLocker, or from the number and both photos for
  /// admin review.
  String? get aadhaarErrorKey {
    if (isAadhaarDone) return null;
    return aadhaarNumberErrorKey ??
        (hasAadhaarPhotos ? null : 'kyc_aadhaar_required');
  }

  /// Text fields both tabs require (the licence photo is checked above);
  /// a verified PAN or licence needs nothing more.
  bool get hasRequiredFields =>
      (isPanDone || panNumberController.text.trim().isNotEmpty) &&
      (isLicenceDone ||
          (drivingLicenceNumberController.text.trim().isNotEmpty &&
              drivingLicenceExpiryController.text.trim().isNotEmpty &&
              _licenceTypes.isNotEmpty));

  static String _licenceErrorKey(int statusCode) => switch (statusCode) {
    // The provider result did not match the saved licence number or DOB.
    400 || 422 => 'licence_verify_rejected',
    401 || 403 => 'licence_verify_unauthorized',
    404 || 503 => 'licence_verify_unavailable',
    500 => 'licence_verify_server_error',
    _ => 'licence_verify_failed',
  };

  /// A rejected check (400/422) shows the API's message, which says what to
  /// correct; other failures show the [fallback] key.
  /// A failed check shows the API's own message (it says what to correct);
  /// without one, the [fallback] key.
  static String _verifyErrorFor(ApiException error, String fallback) {
    final message = error.message.trim();
    return message.isNotEmpty ? message : fallback;
  }

  /// Applies the KYC status (GET /users/me/kyc/digilocker/status), which
  /// also reports PAN and licence checks from earlier visits.
  /// Reads verification flags present in [data] (the KYC record or the
  /// status), keeping ones it does not mention.
  void _readVerificationFlags(Map<String, dynamic> data) {
    // The status says "aadhaarVerified"; the KYC record says
    // "surepassAadhaarVerified".
    bool? flag(String key) {
      for (final name in [
        key,
        'surepass${key[0].toUpperCase()}${key.substring(1)}',
      ]) {
        if (data[name] is bool) return data[name] as bool;
      }
      return null;
    }

    _readDocumentStates(data, record: true);
    _serverAadhaarVerified = flag('aadhaarVerified') ?? _serverAadhaarVerified;
    _serverPanVerified = flag('panVerified') ?? _serverPanVerified;
    _serverLicenceVerified =
        flag('drivingLicenceVerified') ?? _serverLicenceVerified;
    if (flag('drivingLicenceVerified') == true) _licenceNeedsReverify = false;
    // The status has "kycStatus"; the KYC record has "status" and
    // "isKycverified".
    final kycStatus = (data['kycStatus'] ?? data['status'])
        ?.toString()
        .toLowerCase();
    if (kycStatus != null) {
      _kycApproved =
          const {'approved', 'verified'}.contains(kycStatus) ||
          data['isKycverified'] == true;
    }
  }

  /// Re-reads GET /users/me/kyc after the PAN and licence checks, for the
  /// updated status. Fields being edited are left as they are.
  Future<bool> refreshKycStatus() async {
    if (_disposed) return false;
    try {
      final response = await _apiService.get(
        ApiEndpoints.submitKyc,
        requiresAuth: true,
      );
      if (_disposed) return false;
      final data = _responseData(response);
      _existingKyc = data;
      _hasExistingKyc = true;
      _readVerificationFlags(data);
      _fillSavedFields(onlyEmpty: true);
      notifyListeners();
      return true;
    } catch (_) {
      // The checks already passed; a failed refresh does not undo them.
      return false;
    }
  }

  void applyKycStatus(Map<String, dynamic> status) {
    _readDocumentStates(status);
    // Flags the reply leaves out keep their value.
    bool flag(String key, bool current) =>
        status[key] is bool ? status[key] as bool : current;
    _serverAadhaarVerified = flag('aadhaarVerified', _serverAadhaarVerified);
    _serverPanVerified = flag('panVerified', _serverPanVerified);
    _serverLicenceVerified = flag(
      'drivingLicenceVerified',
      _serverLicenceVerified,
    );
    for (final key in const [
      'aadhaarVerified',
      'panVerified',
      'drivingLicenceVerified',
    ]) {
      if (status[key] is bool) _statusFlags[key] = status[key] as bool;
    }
    final completion = status['kycCompletion'];
    if (completion is Map) _completion = Map<String, dynamic>.from(completion);
    if (status['kycStatus'] != null) {
      _aggregateStatus = status['kycStatus'].toString().toLowerCase();
      _kycApproved = const {
        'approved',
        'verified',
      }.contains(status['kycStatus']?.toString().toLowerCase());
    }
    notifyListeners();
    // The read-only summary shows the saved details; load them if needed.
    if (isKycVerified && !_hasExistingKyc && !_isLoading) loadKyc();
  }

  bool _serverAadhaarVerified = false;
  bool _kycApproved = false;

  /// From the status endpoint: the overall decision (`kycStatus`), each
  /// document's flag and `kycCompletion`.
  String? _aggregateStatus;
  final Map<String, bool> _statusFlags = {};
  Map<String, dynamic> _completion = const {};

  /// What the server still needs, of the codes the app can act on. Next of
  /// kin is never one.
  List<String> get missingRequirements {
    final missing = _completion['missingRequirements'];
    if (missing is! List) return const [];
    return [
      for (final code in const [
        'aadhaar_document',
        'driving_licence_document',
        'driving_licence_number',
        'driving_licence_expiry_date',
      ])
        if (missing.contains(code)) code,
    ];
  }

  /// Every check passed, yet the server has not approved the KYC.
  bool get isAwaitingApproval =>
      _aggregateStatus == 'pending' &&
      _completion['documentsVerified'] == true &&
      _completion['profileComplete'] == true;

  String? _requirementError;
  String? get requirementError => _requirementError;

  /// Reads GET /users/me/kyc/digilocker/status again.
  Future<bool> refreshAggregateStatus() async {
    _requirementError = null;
    try {
      final status = await kycService.status();
      if (_disposed) return false;
      applyKycStatus(status);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Saves just the licence number and / or expiry the server is missing,
  /// without asking for verified documents again.
  Future<bool> saveMissingLicenceDetails({
    required bool number,
    required bool expiry,
  }) async {
    _requirementError =
        (number ? drivingLicenceErrorKey : null) ??
        (expiry ? drivingLicenceExpiryErrorKey : null);
    if (_requirementError != null) return false;
    try {
      final response = await _apiService.multipartPatch(
        ApiEndpoints.submitKyc,
        requiresAuth: true,
        fields: {
          if (number)
            'drivingLicenceNumber': normalizeDrivingLicence(
              drivingLicenceNumberController.text,
            ),
          if (expiry)
            'drivingLicenceExpiryDate': _apiDate(
              drivingLicenceExpiryController.text.trim(),
            ),
        },
        files: const {},
      );
      _validateResponse(response);
    } on ApiException catch (error) {
      _requirementError = error.message;
      return false;
    } catch (_) {
      return false;
    }
    return refreshAggregateStatus();
  }

  /// Aadhaar, PAN and licence are all verified (or KYC is approved): the
  /// KYC can no longer be edited and is shown read-only.
  bool get isKycVerified {
    // The server's overall decision, once read, is the only one.
    final status = _aggregateStatus;
    if (status != null) {
      return const {'approved', 'verified'}.contains(status);
    }
    return _kycApproved ||
        // Stored is not approved: manual uploads are stored for review.
        (allDocumentsStored && !KycStoredDocument.types.any(_awaitingAdmin)) ||
        (_serverAadhaarVerified &&
            _serverPanVerified &&
            _serverLicenceVerified &&
            !KycStoredDocument.types.any(_awaitingAdmin)) ||
        // Each verified one way or another (DigiLocker, Surepass, admin).
        (isAadhaarDone && isPanDone && isLicenceDone);
  }

  Map<String, KycStoredDocument> _storedDocuments = const {};

  /// Aadhaar, PAN and licence documents stored on the server, in that order.
  List<KycStoredDocument> get storedDocuments => [
    for (final type in KycStoredDocument.types)
      if (_storedDocuments[type] case final document? when document.available)
        document,
  ];

  /// Details for the PAN and licence ID cards, from the saved KYC (their
  /// PDFs are only pictures), as (translation key, value).
  Map<String, List<(String, String)>> get documentCardDetails => {
    'pan': [
      (
        'pan_number',
        normalizePan(_savedOrTyped('panNumber', panNumberController)),
      ),
    ],
    'drivingLicence': [
      (
        'kyc_card_dl_no',
        normalizeDrivingLicence(
          _savedOrTyped('drivingLicenceNumber', drivingLicenceNumberController),
        ),
      ),
      ('kyc_card_valid_till', drivingLicenceExpiryController.text.trim()),
    ],
  };

  /// The saved KYC value, else what was typed (just verified, not
  /// reloaded); with [typedFirst], what was typed when there is any.
  String _savedOrTyped(
    String key,
    TextEditingController controller, {
    bool typedFirst = false,
  }) {
    final typed = controller.text.trim();
    if (typedFirst && typed.isNotEmpty) return typed;
    final saved = _kycValue(key);
    return saved.isNotEmpty ? saved : typed;
  }

  /// All three documents are verified and stored (GET /kyc/documents).
  bool get allDocumentsStored =>
      storedDocuments.length == KycStoredDocument.types.length;

  /// Fetches the KYC documents, sharing this provider's API client.
  late final SurepassKycService kycService = SurepassKycService(
    apiService: _apiService,
  );

  /// Loads GET /users/me/kyc/documents. A failure keeps the last list.
  Future<void> loadStoredDocuments() async {
    try {
      final documents = await kycService.documents();
      if (_disposed) return;
      _storedDocuments = documents;
      notifyListeners();
    } catch (_) {
      // Without the list the form shows as usual.
    }
  }

  static String _panErrorKey(int statusCode) => switch (statusCode) {
    400 || 422 => 'pan_verify_rejected',
    401 || 403 => 'pan_verify_unauthorized',
    404 || 503 => 'pan_verify_unavailable',
    _ => 'pan_verify_failed',
  };

  /// Verifies the PAN saved in KYC against the profile name. The endpoint
  /// takes no input, so KYC must be saved first.
  Future<bool> verifyPan() async {
    if (isLoading || _disposed) return false;
    final pan = normalizePan(panNumberController.text);
    _panVerifiedFor = null;
    _panVerificationError = null;
    _isVerifyingPan = true;
    notifyListeners();
    try {
      final response = await _apiService.post(
        ApiEndpoints.verifyPan,
        {},
        requiresAuth: true,
      );
      if (_disposed) return false;
      final data = response is Map ? response['data'] : null;
      if (response is! Map ||
          response['status'] == false ||
          data is! Map ||
          data['panVerified'] != true) {
        throw ApiException(statusCode: 0, message: '');
      }
      _panVerifiedFor = pan;
      return true;
    } on ApiException catch (error) {
      _panVerificationError = _verifyErrorFor(
        error,
        _panErrorKey(error.statusCode),
      );
      return false;
    } catch (_) {
      _panVerificationError = 'pan_verify_failed';
      return false;
    } finally {
      _isVerifyingPan = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Verifies the licence saved on the server against the profile date of
  /// birth. The endpoint takes no input, so KYC must be saved first.
  Future<bool> verifyDrivingLicence() async {
    if (isLoading || _disposed) return false;
    // Nothing typed (e.g. re-verifying after the classes changed): the
    // saved licence.
    final licence = normalizeDrivingLicence(
      _savedOrTyped(
        'drivingLicenceNumber',
        drivingLicenceNumberController,
        typedFirst: true,
      ),
    );
    _licenceVerifiedFor = null;
    _licenceVerificationError = null;
    _isVerifyingLicence = true;
    notifyListeners();
    try {
      final response = await _apiService.post(
        ApiEndpoints.verifyDrivingLicense,
        {},
        requiresAuth: true,
      );
      if (_disposed) return false;
      final data = response is Map ? response['data'] : null;
      final verified =
          response is Map &&
          response['status'] != false &&
          data is Map &&
          (data['drivingLicenceVerified'] == true || data['verified'] == true);
      if (!verified) {
        throw ApiException(statusCode: 400, message: '');
      }
      _licenceVerifiedFor = licence;
      _licenceNeedsReverify = false;
      // The check returns the licence's expiry (YYYY-MM-DD).
      final expiry = _parseDate(
        data['drivingLicenceExpiryDate']?.toString() ?? '',
      );
      if (expiry != null) {
        drivingLicenceExpiryController.text = DateFormat(
          'dd/MM/yyyy',
        ).format(expiry);
      }
      return true;
    } on ApiException catch (error) {
      _licenceVerificationError = _verifyErrorFor(
        error,
        _licenceErrorKey(error.statusCode),
      );
      return false;
    } catch (_) {
      _licenceVerificationError = 'licence_verify_failed';
      return false;
    } finally {
      _isVerifyingLicence = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Digits only, e.g. "2341 2341 2346" -> "234123412346".
  static String normalizeAadhaar(String value) =>
      value.replaceAll(RegExp(r'\D'), '');

  /// UIDAI Aadhaar: 12 digits, never starting with 0 or 1, and the last digit
  /// is a Verhoeff checksum.
  /// Single spaces, trimmed: "ramesh  kumar " → "ramesh kumar".
  static String normalizeName(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// The name as on the Aadhaar: letters, spaces, dots and apostrophes.
  static String? aadhaarNameErrorFor(String value) {
    final name = normalizeName(value);
    if (name.isEmpty) return 'field_required';
    if (name.length < 2 || !RegExp(r"^[A-Za-z][A-Za-z .']*$").hasMatch(name)) {
      return 'invalid_aadhaar_name';
    }
    return null;
  }

  /// Date of birth typed DD/MM/YYYY: a real date, 1900 on, at least 18
  /// years ago (a licence holder).
  static String? licenceDobErrorFor(String value, {DateTime? now}) {
    final text = value.trim();
    if (text.isEmpty) return 'kyc_dob_required';
    final DateTime date;
    try {
      date = DateFormat('dd/MM/yyyy').parseStrict(text);
    } on FormatException {
      return 'invalid_date_of_birth';
    }
    final today = now ?? DateTime.now();
    final adult = DateTime(today.year - 18, today.month, today.day);
    if (date.isBefore(DateTime(1900)) || date.isAfter(adult)) {
      return 'licence_dob_out_of_range';
    }
    return null;
  }

  /// DD/MM/YYYY → YYYY-MM-DD; empty when it isn't a date.
  static String apiDate(String value) {
    try {
      return DateFormat(
        'yyyy-MM-dd',
      ).format(DateFormat('dd/MM/yyyy').parseStrict(value.trim()));
    } on FormatException {
      return '';
    }
  }

  /// Year of birth: four digits, 1900 up to this year.
  static String? yobErrorFor(String value, {DateTime? now}) {
    final text = value.trim();
    if (text.isEmpty) return 'field_required';
    final year = int.tryParse(text);
    final thisYear = (now ?? DateTime.now()).year;
    if (text.length != 4 || year == null || year < 1900 || year > thisYear) {
      return 'invalid_yob';
    }
    return null;
  }

  static String? aadhaarNumberErrorFor(String value) {
    final aadhaar = normalizeAadhaar(value);
    if (aadhaar.isEmpty) return 'field_required';
    if (!RegExp(r'^[2-9][0-9]{11}$').hasMatch(aadhaar) ||
        !_verhoeffValid(aadhaar)) {
      return 'invalid_aadhaar_number';
    }
    return null;
  }

  static const _verhoeffD = [
    [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
    [1, 2, 3, 4, 0, 6, 7, 8, 9, 5],
    [2, 3, 4, 0, 1, 7, 8, 9, 5, 6],
    [3, 4, 0, 1, 2, 8, 9, 5, 6, 7],
    [4, 0, 1, 2, 3, 9, 5, 6, 7, 8],
    [5, 9, 8, 7, 6, 0, 4, 3, 2, 1],
    [6, 5, 9, 8, 7, 1, 0, 4, 3, 2],
    [7, 6, 5, 9, 8, 2, 1, 0, 4, 3],
    [8, 7, 6, 5, 9, 3, 2, 1, 0, 4],
    [9, 8, 7, 6, 5, 4, 3, 2, 1, 0],
  ];
  static const _verhoeffP = [
    [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
    [1, 5, 7, 6, 2, 8, 3, 0, 9, 4],
    [5, 8, 0, 3, 7, 9, 6, 1, 4, 2],
    [8, 9, 1, 6, 0, 4, 3, 5, 2, 7],
    [9, 4, 5, 3, 1, 2, 6, 8, 7, 0],
    [4, 2, 8, 6, 5, 7, 3, 9, 0, 1],
    [2, 7, 9, 3, 8, 0, 6, 4, 1, 5],
    [7, 0, 4, 6, 9, 1, 3, 2, 5, 8],
  ];

  static bool _verhoeffValid(String digits) {
    var check = 0;
    for (var i = 0; i < digits.length; i++) {
      final digit = digits.codeUnitAt(digits.length - 1 - i) - 48;
      check = _verhoeffD[check][_verhoeffP[i % 8][digit]];
    }
    return check == 0;
  }

  /// Uppercase with spaces removed, e.g. "abcpe 1234f" -> "ABCPE1234F".
  static String normalizePan(String value) =>
      value.replaceAll(RegExp(r'\s'), '').toUpperCase();

  /// Uppercase with spaces/hyphens removed, so the number printed on the card
  /// ("MH14 20110062821", "MH-1420110062821") becomes "MH1420110062821".
  static String normalizeDrivingLicence(String value) =>
      value.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();

  /// Income Tax PAN: 5 letters, 4 digits, 1 letter. The 4th letter is the
  /// holder type; personal KYC needs an individual PAN (`P`).
  static String? panErrorFor(String value) {
    final pan = normalizePan(value);
    if (pan.isEmpty) return 'field_required';
    if (!RegExp(r'^[A-Z]{3}[ABCFGHJLPT][A-Z][0-9]{4}[A-Z]$').hasMatch(pan)) {
      return 'invalid_pan_number';
    }
    return pan[3] == 'P' ? null : 'pan_not_individual';
  }

  /// Sarathi licence number: state code (2 letters) + RTO code (2 digits)
  /// + year of issue (4 digits) + serial (7 digits) = 15 characters.
  static String? drivingLicenceErrorFor(String value, {DateTime? now}) {
    final licence = normalizeDrivingLicence(value);
    if (licence.isEmpty) return 'field_required';
    if (!RegExp(r'^[A-Z]{2}[0-9]{13}$').hasMatch(licence)) {
      return 'invalid_driving_licence_number';
    }
    if (!indianStateCodes.contains(licence.substring(0, 2))) {
      return 'invalid_driving_licence_state';
    }
    final year = int.parse(licence.substring(4, 8));
    if (year < 1950 || year > (now ?? DateTime.now()).year) {
      return 'invalid_driving_licence_number';
    }
    return null;
  }

  String? get panErrorKey => panErrorFor(panNumberController.text);

  String? get drivingLicenceErrorKey =>
      drivingLicenceErrorFor(drivingLicenceNumberController.text);

  String? get drivingLicenceExpiryErrorKey {
    final text = drivingLicenceExpiryController.text.trim();
    if (text.isEmpty) return 'field_required';
    final expiryDate = _parseDate(text);
    if (expiryDate == null) return 'invalid_driving_licence_expiry';
    final today = DateUtils.dateOnly(DateTime.now());
    return expiryDate.isAfter(today) ? null : 'expired_driving_licence';
  }

  String? validateIdentityFields() {
    final identityError =
        (isPanDone ? null : panErrorKey) ??
        (isLicenceDone
            ? null
            : drivingLicenceErrorKey ??
                  drivingLicenceTypesErrorKey ??
                  drivingLicenceExpiryErrorKey);
    if (identityError != null) return identityError;
    // Next of kin is optional; a number that is entered must be valid.
    if (nextOfKinPhoneController.text.trim().isNotEmpty &&
        !PhoneNumberUtils.isValidIndianMobile(nextOfKinPhoneController.text)) {
      return 'invalid_phone';
    }
    return null;
  }

  void setAadhaarFrontFile(XFile file) {
    _aadhaarFrontFile = file;
    notifyListeners();
  }

  void setAadhaarBackFile(XFile file) {
    _aadhaarBackFile = file;
    notifyListeners();
  }

  void setDrivingLicenceFile(XFile file) {
    _drivingLicenceFile = file;
    notifyListeners();
  }

  void setAadhaarVerifiedByDigilocker(bool value) {
    if (_aadhaarVerifiedByDigilocker == value) return;
    _aadhaarVerifiedByDigilocker = value;
    notifyListeners();
  }

  String _savedExpiry() {
    final expiry = _kycValue('drivingLicenceExpiryDate');
    final parsed = _parseDate(expiry);
    return parsed == null ? expiry : DateFormat('dd/MM/yyyy').format(parsed);
  }

  /// Copies the saved KYC into the form; with [onlyEmpty], fields the driver
  /// is editing are left as they are.
  void _fillSavedFields({bool onlyEmpty = false}) {
    void fill(TextEditingController controller, String value) {
      if (onlyEmpty && controller.text.trim().isNotEmpty) return;
      controller.text = value;
    }

    // PAN and licence numbers are not copied in: the Manual tab's fields
    // start empty for the driver to type. Cards read the saved values.
    if (!onlyEmpty) {
      panNumberController.clear();
      drivingLicenceNumberController.clear();
    }
    fill(drivingLicenceExpiryController, _savedExpiry());
    if (!onlyEmpty || _licenceTypes.isEmpty) {
      _licenceTypes = savedLicenceTypes.toSet();
    }
    fill(nextOfKinNameController, _kycValue('nextOfKinName'));
    fill(
      nextOfKinPhoneController,
      PhoneNumberUtils.localDigits(_kycValue('nextOfKinPhone')),
    );
  }

  void setTermsAccepted(bool value) {
    _termsAccepted = value;
    notifyListeners();
  }

  void resetForm() {
    _licenceVerifiedFor = null;
    _licenceVerificationError = null;
    _panVerifiedFor = null;
    _panVerificationError = null;
    _serverPanVerified = false;
    _serverLicenceVerified = false;
    _serverAadhaarVerified = false;
    _kycApproved = false;
    _licenceTypes = {};
    _licenceNeedsReverify = false;
    aadhaarNumberController.clear();
    aadhaarNameController.clear();
    aadhaarYobController.clear();
    licenceDobController.clear();
    panNumberController.clear();
    drivingLicenceNumberController.clear();
    drivingLicenceExpiryController.clear();
    nextOfKinNameController.clear();
    nextOfKinPhoneController.clear();
    _aadhaarFrontFile = null;
    _aadhaarBackFile = null;
    _drivingLicenceFile = null;
    _termsAccepted = false;
    _aadhaarVerifiedByDigilocker = false;
    _aggregateStatus = null;
    _statusFlags.clear();
    _completion = const {};
    _errorMessage = null;
    _existingKyc = const {};
    _hasExistingKyc = false;
    _storedDocuments = const {};
    _documentStates = const {};
    _rejectionReasons = const {};
    _recordStates = const {};
    _recordReasons = const {};
    _rawStatuses = const {};
    notifyListeners();
  }

  Future<bool> loadKyc() async {
    _setLoading(true);
    _errorMessage = null;
    try {
      final response = await _apiService.get(
        ApiEndpoints.submitKyc,
        requiresAuth: true,
      );
      final data = _responseData(response);
      _existingKyc = data;
      _hasExistingKyc = true;
      _readVerificationFlags(data);
      _fillSavedFields();
      _termsAccepted = true;
      return true;
    } on ApiException catch (error) {
      if (error.statusCode == 404 || error.errorCode == 'NOT_FOUND') {
        _existingKyc = const {};
        _hasExistingKyc = false;
        aadhaarNumberController.clear();
        panNumberController.clear();
        drivingLicenceNumberController.clear();
        drivingLicenceExpiryController.clear();
        nextOfKinNameController.clear();
        nextOfKinPhoneController.clear();
        _aadhaarFrontFile = null;
        _aadhaarBackFile = null;
        _drivingLicenceFile = null;
        _licenceTypes = {};
        _termsAccepted = false;
        _errorMessage = null;
        return true;
      }
      _errorMessage = error.message;
      return false;
    } catch (_) {
      _errorMessage = 'Unable to load KYC details';
      return false;
    } finally {
      _setLoading(false);
    }
  }

  /// PAN typed to add manually (DigiLocker didn't share it).
  bool get wantsManualPan =>
      !isPanDone && panNumberController.text.trim().isNotEmpty;

  /// Licence number typed to add manually.
  bool get wantsManualLicence =>
      !isLicenceDone && drivingLicenceNumberController.text.trim().isNotEmpty;

  /// What's wrong with the manually typed PAN / licence number, as a
  /// translation key.
  String? get manualIdentityErrorKey =>
      (wantsManualPan ? panErrorKey : null) ??
      (wantsManualLicence
          ? drivingLicenceErrorKey ?? drivingLicenceTypesErrorKey
          : null);

  /// Saves the manually typed PAN and/or licence number (PATCH
  /// /users/me/kyc, multipart) so they can be verified. The licence expiry
  /// comes from the licence check; a picked licence photo goes along.
  Future<bool> saveManualIdentity() async {
    final validationError = manualIdentityErrorKey;
    if (validationError != null) {
      _errorMessage = validationError;
      notifyListeners();
      return false;
    }
    _setLoading(true);
    _errorMessage = null;
    try {
      final response = await _apiService.multipartPatch(
        ApiEndpoints.submitKyc,
        requiresAuth: true,
        fields: {
          if (wantsManualPan)
            'panNumber': normalizePan(panNumberController.text),
          if (wantsManualLicence) ...{
            'drivingLicenceNumber': normalizeDrivingLicence(
              drivingLicenceNumberController.text,
            ),
            ..._licenceTypesField,
          },
        },
        files: {
          if (wantsManualLicence && _drivingLicenceFile != null)
            'drivingLicenceFile': _drivingLicenceFile!.path,
        },
      );
      _validateResponse(response);
      _hasExistingKyc = true;
      if (wantsManualLicence) _rememberSavedLicenceTypes();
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

  /// Saves changed licence classes on an already verified licence (PATCH
  /// /users/me/kyc, `drivingLicenceTypes`). The server resets the licence
  /// verification when they change, so the saved licence is verified again
  /// straight after. Returns null when saved and verified again; otherwise
  /// a translation key or the server's message, and the licence then has
  /// to be verified again from the KYC form.
  Future<String?> updateLicenceTypes() async {
    if (drivingLicenceTypesErrorKey case final error?) return error;
    if (!licenceTypesChanged) return null;
    if (isLoading || _disposed) return null;
    _setLoading(true);
    _errorMessage = null;
    try {
      final response = await _apiService.multipartPatch(
        ApiEndpoints.submitKyc,
        requiresAuth: true,
        fields: _licenceTypesField,
        files: const {},
      );
      _validateResponse(response);
    } on ApiException catch (error) {
      final message = error.message.trim();
      return message.isEmpty ? 'network_error' : message;
    } catch (_) {
      return 'network_error';
    } finally {
      _setLoading(false);
    }
    _rememberSavedLicenceTypes();
    _licenceNeedsReverify = true;
    _serverLicenceVerified = false;
    _licenceVerifiedFor = null;
    notifyListeners();
    if (!await verifyDrivingLicence()) {
      return licenceVerificationError ?? 'licence_verify_failed';
    }
    await refreshKycStatus();
    return null;
  }

  /// Saves the KYC with PATCH /users/me/kyc; a driver with no KYC record
  /// yet (404) is created with POST instead.
  Future<bool> submitKyc() async {
    final verificationError =
        aadhaarErrorKey ??
        drivingLicencePhotoErrorKey ??
        (isLicenceDone ? null : drivingLicenceTypesErrorKey) ??
        (isPanDone ? null : panErrorKey);
    if (verificationError != null) {
      _errorMessage = verificationError;
      notifyListeners();
      return false;
    }
    _setLoading(true);
    _errorMessage = null;
    try {
      // DigiLocker already holds the verified Aadhaar on the server, so the
      // photos from the Manual tab are not sent with it.
      final manualAadhaar = !isAadhaarDone;
      // The KYC endpoint rejects unknown fields and has no Aadhaar number
      // field; the number is only checked locally. Aadhaar is verified by
      // the separate DigiLocker flow.
      // A verified PAN or licence is already on the server and is not
      // sent again (the licence may have no expiry to send).
      final fields = <String, String>{
        if (!isPanDone) 'panNumber': normalizePan(panNumberController.text),
        if (!isLicenceDone) ...{
          'drivingLicenceNumber': normalizeDrivingLicence(
            drivingLicenceNumberController.text,
          ),
          'drivingLicenceExpiryDate': _apiDate(
            drivingLicenceExpiryController.text.trim(),
          ),
          ..._licenceTypesField,
        },
        if (nextOfKinNameController.text.trim().isNotEmpty)
          'nextOfKinName': nextOfKinNameController.text.trim(),
        if (nextOfKinPhoneController.text.trim().isNotEmpty)
          'nextOfKinPhone': PhoneNumberUtils.toApi(
            nextOfKinPhoneController.text,
          ),
      };
      final files = <String, String>{
        if (manualAadhaar && _aadhaarFrontFile != null)
          'aadhaarFrontFile': _aadhaarFrontFile!.path,
        if (manualAadhaar && _aadhaarBackFile != null)
          'aadhaarBackFile': _aadhaarBackFile!.path,
        if (!isLicenceDone && _drivingLicenceFile != null)
          'drivingLicenceFile': _drivingLicenceFile!.path,
      };
      dynamic response;
      try {
        response = await _apiService.multipartPatch(
          ApiEndpoints.submitKyc,
          requiresAuth: true,
          fields: fields,
          files: files,
        );
      } on ApiException catch (error) {
        if (error.statusCode != 404 && error.errorCode != 'NOT_FOUND') {
          rethrow;
        }
        response = await _apiService.multipartPost(
          ApiEndpoints.submitKyc,
          requiresAuth: true,
          fields: fields,
          files: files,
        );
      }
      _validateResponse(response);
      _hasExistingKyc = true;
      if (!isLicenceDone) _rememberSavedLicenceTypes();
      // The server decides approval again from what is now saved.
      await refreshAggregateStatus();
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

  Map<String, dynamic> _responseData(dynamic response) {
    if (response is! Map) {
      throw ApiException(statusCode: 0, message: 'Invalid server response');
    }
    dynamic rawData = response['data'] ?? response;
    if (rawData is List && rawData.isNotEmpty) rawData = rawData.first;
    if (rawData is Map) {
      final rawKyc = rawData['kyc'] ?? rawData['kycDetails'];
      return Map<String, dynamic>.from(rawKyc is Map ? rawKyc : rawData);
    }
    throw ApiException(statusCode: 0, message: 'KYC data is missing');
  }

  String _kycValue(String key) {
    final value = _rawKycValue(key);
    if (value is Map || value is List) {
      return ImageUrlUtils.resolve(value);
    }
    return value?.toString().trim() ?? '';
  }

  /// The saved value under [key] or one of the names the backend uses for
  /// it, e.g. aadhaarFrontFile / aadhaarFrontFileKey / aadhaarFrontUrl. Also
  /// looks inside a nested `documents` object.
  dynamic _rawKycValue(String key) {
    final names = <String>[
      key,
      // The backend spells it "license" in places (driving-license/verify).
      if (key.contains('Licence')) key.replaceAll('Licence', 'License'),
    ];
    final aliases = <String>[
      for (final name in names) ...[
        name,
        if (name.endsWith('File'))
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
            name.replaceFirst(RegExp(r'File$'), suffix),
        if (name.endsWith('ExpiryDate'))
          name.replaceFirst('ExpiryDate', 'Expiry'),
      ],
    ];
    final documents = _existingKyc['documents'];
    for (final source in [_existingKyc, if (documents is Map) documents]) {
      for (final alias in aliases) {
        final value = source[alias];
        if (value == null) continue;
        if (value is Map || value is List) {
          if (ImageUrlUtils.resolve(value).isNotEmpty) return value;
          continue;
        }
        final text = value.toString().trim();
        if (text.isNotEmpty && text != 'null') return text;
      }
    }
    return null;
  }

  String _apiDate(String value) {
    final parsed = _parseDate(value);
    if (parsed == null) {
      throw ApiException(statusCode: 0, message: 'Invalid licence expiry date');
    }
    return DateFormat('yyyy-MM-dd').format(parsed);
  }

  DateTime? _parseDate(String value) {
    for (final format in [DateFormat('dd/MM/yyyy'), DateFormat('yyyy-MM-dd')]) {
      try {
        return DateUtils.dateOnly(format.parseStrict(value));
      } on FormatException {
        // Try the next supported format.
      }
    }
    return null;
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
        message: message ?? 'KYC submission failed',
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
    AppPreferences.sessionEnded.removeListener(resetForm);
    aadhaarNumberController.dispose();
    aadhaarNameController.dispose();
    aadhaarYobController.dispose();
    licenceDobController.dispose();
    panNumberController.dispose();
    drivingLicenceNumberController.dispose();
    drivingLicenceExpiryController.dispose();
    nextOfKinNameController.dispose();
    nextOfKinPhoneController.dispose();
    super.dispose();
  }
}
