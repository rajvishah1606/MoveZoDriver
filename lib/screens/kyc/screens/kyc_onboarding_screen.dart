import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/routes/app_navigator.dart';
import '../../../core/routes/app_pages.dart';
// import '../../../core/widgets/movezo_mobile_number_field.dart';
import '../../../core/services/surepass_kyc_service.dart';
import '../provider/kyc_provider.dart';
import '../../profile/provider/profile_provider.dart';
import '../widgets/kyc_form_components.dart';
import '../widgets/kyc_stored_documents.dart';
import '../widgets/manual_kyc_documents.dart';
import '../widgets/surepass_kyc_panel.dart';
import '../../../core/widgets/legal_consent_checkbox.dart';

class KycOnboardingScreen extends StatefulWidget {
  const KycOnboardingScreen({super.key});

  @override
  State<KycOnboardingScreen> createState() => _KycOnboardingScreenState();
}

class _KycOnboardingScreenState extends State<KycOnboardingScreen> {
  bool _initialized = false;
  bool _isUpdate = false;

  /// 0 = upload documents manually (v3 manual verification, else admin
  /// review), 1 = DigiLocker (optional; opens first).
  int _method = 1;

  /// The driver chose the DigiLocker tab themselves (it stays selected).
  bool _pickedDigilocker = false;

  /// Bumped to make the DigiLocker panel open DigiLocker.
  int _digilockerStart = 0;

  /// DPDP Act consent, needed before any document is verified.
  bool _consent = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final arguments = ModalRoute.of(context)?.settings.arguments;
    _isUpdate = arguments is Map && arguments['isUpdate'] == true;
    // Stored documents decide whether only the documents are shown.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<KycProvider>();
      provider.loadStoredDocuments();
      // Each document's state, including manual uploads under admin review.
      provider.loadDocumentStatuses();
    });
    // Licence verification needs the profile date of birth; load the
    // profile to know whether to ask for it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final profile = context.read<ProfileProvider?>();
      if (profile != null && profile.user.isEmpty) profile.load();
    });
    // Also during sign-up: a driver who verified documents on an earlier
    // visit is not asked for them again. A new driver has none (404).
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final provider = context.read<KycProvider>();
      final loaded = await provider.loadKyc();
      if (!mounted || loaded || !_isUpdate) return;
      _showError(context, provider.errorMessage ?? 'network_error'.tr());
    });
  }

  void _showError(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: AppLocalizedText(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade700,
        ),
      );
  }

  Future<void> _submit(BuildContext context, KycProvider provider) async {
    FocusScope.of(context).unfocus();
    // Aadhaar is compulsory: verified (DigiLocker or Surepass), or uploaded
    // on the Manual tab and waiting for an admin.
    if (!_consent) {
      _showError(context, 'consent_required'.tr());
      return;
    }
    if (!_aadhaarSubmitted(provider)) {
      if (_method == 1) {
        _showError(context, 'kyc_digilocker_required'.tr());
        setState(() => _digilockerStart++);
      } else {
        _showError(context, 'kyc_aadhaar_required_manual'.tr());
      }
      return;
    }
    // PAN or licence still missing: KYC isn't complete without them; the
    // driver may upload now or continue and finish later from Profile.
    if (_pendingDocuments(provider) case final pending
        when pending.isNotEmpty) {
      if (!await _confirmIncompleteKyc(context, pending)) {
        if (mounted) setState(() => _method = 0);
        return;
      }
      if (!context.mounted) return;
    }
    _finish(context, provider);
  }

  static bool _aadhaarSubmitted(KycProvider provider) =>
      provider.isSubmitted('aadhaar');

  /// Translation keys of the documents not verified yet (Aadhaar comes
  /// first, from DigiLocker).
  static List<String> _pendingDocuments(KycProvider provider) => [
    if (!provider.isSubmitted('pan')) 'pan',
    if (!provider.isSubmitted('drivingLicence')) 'driving_licence',
  ];

  static String _documentNames(List<String> keys) =>
      keys.map((key) => key.tr()).join(' & ');

  /// "PAN isn't verified yet…" with Verify now / Later; true to continue.
  Future<bool> _confirmIncompleteKyc(
    BuildContext context,
    List<String> pending,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: AppLocalizedText('kyc_pending_title'.tr()),
          content: AppLocalizedText(
            'kyc_pending_dialog_body'.tr(args: [_documentNames(pending)]),
          ),
          actions: [
            TextButton(
              key: const ValueKey('kyc-pending-later'),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: AppLocalizedText('kyc_later'.tr()),
            ),
            FilledButton(
              key: const ValueKey('kyc-pending-verify'),
              onPressed: () => Navigator.pop(dialogContext, false),
              style: FilledButton.styleFrom(backgroundColor: colorsecondary),
              child: AppLocalizedText('kyc_verify_now'.tr()),
            ),
          ],
        ),
      ) ??
      false;

  /// Opened from My Profile: once nothing is left to upload, go back so
  /// the profile shows each document as Pending (admin) or Verified.
  void _afterManualSubmit(BuildContext context, KycProvider provider) {
    if (!_isUpdate || !mounted) return;
    if (!KycStoredDocument.types.every(provider.isSubmitted)) return;
    provider.resetForm();
    Navigator.pop(context, true);
  }

  void _finish(BuildContext context, KycProvider provider) {
    provider.resetForm();
    if (_isUpdate) {
      Navigator.pop(context, true);
    } else {
      AppNavigator.pushReplacement(context, Routes.bankDetails);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<KycProvider>();
    // Read-only only when nothing is left to upload: an approved KYC with
    // the licence (or PAN) still missing must still ask for it.
    if (provider.isKycVerified &&
        KycStoredDocument.types.every(provider.isSubmitted)) {
      return _verifiedPage(context, provider);
    }
    // DigiLocker only verifies Aadhaar: once Aadhaar is in, the rest (PAN,
    // driving licence) is uploaded on the Manual tab, so open there.
    if (_method == 1 && !_pickedDigilocker && provider.isAadhaarDone) {
      _method = 0;
    }
    final digilocker = _method == 1;
    // Verified documents as ID cards above the form (as on My Profile);
    // the form asks only for what is left.
    // DigiLocker is the only method now (Manual tab commented out), so the
    // verified cards show on it too.
    // final cards = digilocker ? const [] : provider.storedDocuments;
    final hasCards = _VerifiedDocumentCards.any(provider);
    // Nothing left to upload; some document is with an admin.
    final awaitingReview =
        KycStoredDocument.types.every(provider.isSubmitted) &&
        KycStoredDocument.types.any(provider.isUnderReview);
    // Aadhaar is in, but DigiLocker didn't share the PAN or licence.
    final pendingAfterDigilocker =
        digilocker &&
        _aadhaarSubmitted(provider) &&
        _pendingDocuments(provider).isNotEmpty;
    return KycFormPage(
      title: _isUpdate ? 'kyc_details' : 'kyc_onboarding',
      buttonLabel: 'continue',
      // Opened from Profile: back-button header instead of the logo.
      showLogo: !_isUpdate,
      isLoading: provider.isLoading,
      onBack: provider.resetForm,
      onSkip: _isUpdate
          ? null
          : () {
              provider.resetForm();
              AppNavigator.pushAndRemoveUntil(context, Routes.driverHome);
            },
      onNext: () => _submit(context, provider),
      // Each document is uploaded on its own card, so from Profile there is
      // no button. Registration shows Continue on the Manual tab, and on the
      // DigiLocker tab once Aadhaar is in.
      showButton: !_isUpdate && (!digilocker || _aadhaarSubmitted(provider)),
      // Verified documents as ID cards; the tabs below ask only for the
      // rest.
      aboveCard: hasCards ? _VerifiedDocumentCards(provider: provider) : null,
      children: [
        if (awaitingReview) const _AwaitingReviewNote(),
        if (!awaitingReview) ...[
          LegalConsentCheckbox(
            textKey: 'kyc_consent_text',
            value: _consent,
            onChanged: (v) => setState(() {
              _consent = v;
              // DigiLocker opens as soon as consent is given.
              if (v && _method == 1 && !provider.isAadhaarDone) {
                _digilockerStart++;
              }
            }),
          ),
          const SizedBox(height: 14),
          // DigiLocker (optional) or Manual upload; documents verified
          // either way show as ID cards above.
          KycMethodTabs(
            key: const ValueKey('kyc-method-tabs'),
            selectedIndex: _method,
            labels: ['kyc_method_manual'.tr(), 'kyc_method_digilocker'.tr()],
            icons: const [Icons.upload_file_outlined, Icons.shield_outlined],
            onChanged: (index) => setState(() {
              // Choosing DigiLocker goes straight to DigiLocker.
              if (index == 1 &&
                  _method != 1 &&
                  !provider.isAadhaarDone &&
                  _consent) {
                _digilockerStart++;
              }
              _pickedDigilocker = index == 1;
              _method = index;
            }),
          ),
          const SizedBox(height: 18),
          // Manual: each document checked by Surepass, else by an admin.
          Visibility(
            visible: !digilocker,
            maintainState: true,
            child: KycSectionTitle(
              title: 'kyc_manual_title'.tr(),
              description: 'kyc_manual_upload_desc'.tr(),
            ),
          ),
          if (!digilocker) const SizedBox(height: 12),
          Visibility(
            visible: !digilocker,
            maintainState: true,
            child: _ConsentGate(
              open: _consent,
              child: ManualKycDocuments(
                onChanged: () => _afterManualSubmit(context, provider),
              ),
            ),
          ),
          if (digilocker && !provider.isAadhaarDone) ...[
            KycSectionTitle(
              title: 'kyc_aadhaar_card'.tr(),
              description: 'kyc_digilocker_optional_desc'.tr(),
            ),
            const SizedBox(height: 12),
          ],
          // // Both tabs stay alive so DigiLocker status and picked photos
          // // survive switching back and forth.
          // IndexedStack(
          // index: _method,
          // sizing: StackFit.loose,
          // children: [
          // Visibility(
          // visible: _method == 0,
          // maintainState: true,
          // child: Column(
          // children: [
          // // Aadhaar already verified: no fields.
          // if (provider.isAadhaarDone)
          // const _DigilockerVerifiedNote()
          // else ...[
          // KycTextField(
          // label: 'aadhaar_number',
          // controller: provider.aadhaarNumberController,
          // keyboardType: TextInputType.number,
          // errorText: _showValidation
          // ? provider.aadhaarNumberErrorKey?.tr()
          // : null,
          // onChanged: _refreshErrors,
          // inputFormatters: [
          // FilteringTextInputFormatter.digitsOnly,
          // LengthLimitingTextInputFormatter(12),
          // ],
          // ),
          // const SizedBox(height: 15),
          // KycUploadField(
          // label: 'aadhaar_front_photo',
          // imageUrl: provider.existingFileUrl('aadhaarFrontFile'),
          // fileName:
          // provider
          // .existingFileName('aadhaarFrontFile')
          // .isNotEmpty
          // ? provider.existingFileName('aadhaarFrontFile')
          // : 'select_image'.tr(),
          // onSelected: provider.setAadhaarFrontFile,
          // errorText:
          // _showValidation &&
          // provider.aadhaarFrontFile == null &&
          // provider
          // .existingFileName('aadhaarFrontFile')
          // .isEmpty
          // ? 'field_required'.tr()
          // : null,
          // ),
          // const SizedBox(height: 15),
          // KycUploadField(
          // label: 'aadhaar_back_photo',
          // imageUrl: provider.existingFileUrl('aadhaarBackFile'),
          // fileName:
          // provider
          // .existingFileName('aadhaarBackFile')
          // .isNotEmpty
          // ? provider.existingFileName('aadhaarBackFile')
          // : 'select_image'.tr(),
          // onSelected: provider.setAadhaarBackFile,
          // errorText:
          // _showValidation &&
          // provider.aadhaarBackFile == null &&
          // provider
          // .existingFileName('aadhaarBackFile')
          // .isEmpty
          // ? 'field_required'.tr()
          // : null,
          // ),
          // ],
          // ],
          // ),
          // ),
          // Hidden once Aadhaar is verified, but kept running so its status
          // updates continue.
          Visibility(
            visible: _method == 1 && !provider.isAadhaarDone,
            maintainState: true,
            child: _ConsentGate(
              open: _consent,
              child: SurepassKycPanel(
                savedKyc: provider.hasExistingKyc,
                disabled: provider.isLoading,
                onVerifiedChanged: provider.setAadhaarVerifiedByDigilocker,
                onStatusChanged: (status) {
                  provider.applyKycStatus(status);
                  // DigiLocker may have stored a document since.
                  provider.loadStoredDocuments();
                },
                startRequest: _digilockerStart,
                showLicenceCheck: false,
              ),
            ),
          ),
          // DigiLocker didn't share the PAN or licence: they are uploaded
          // on the Manual tab (v3 manual verification).
          if (pendingAfterDigilocker) ...[
            KycPendingNotice(
              documents: _documentNames(_pendingDocuments(provider)),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const ValueKey('kyc-upload-manually'),
              onPressed: () => setState(() => _method = 0),
              icon: const Icon(Icons.upload_file_outlined, size: 18),
              label: AppLocalizedText('kyc_upload_manually'.tr()),
            ),
          ],
          // Typed PAN / licence numbers verified without a document (before
          // v3 manual verification), kept for reference:
          // if (licenceUpload) ...[
          // KycPendingNotice(
          // documents: _documentNames(_pendingDocuments(provider)),
          // ),
          // const SizedBox(height: 18),
          // // Names only what is still pending, e.g. "PAN".
          // KycSectionTitle(
          // title: _documentNames(_pendingDocuments(provider)),
          // description: 'kyc_manual_identity_desc'.tr(),
          // ),
          // const SizedBox(height: 12),
          // if (!provider.isPanDone) ...[
          // KycTextField(
          // label: 'pan_number',
          // controller: provider.panNumberController,
          // errorText: _showValidation && provider.wantsManualPan
          // ? provider.panErrorKey?.tr()
          // : null,
          // onChanged: _refreshErrors,
          // textCapitalization: TextCapitalization.characters,
          // inputFormatters: [
          // FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
          // LengthLimitingTextInputFormatter(10),
          // UpperCaseTextFormatter(),
          // ],
          // ),
          // const SizedBox(height: 15),
          // ],
          // if (!provider.isLicenceDone) ...[
          // KycTextField(
          // label: 'driving_licence_no',
          // controller: provider.drivingLicenceNumberController,
          // errorText: _showValidation && provider.wantsManualLicence
          // ? provider.drivingLicenceErrorKey?.tr()
          // : null,
          // onChanged: _refreshErrors,
          // textCapitalization: TextCapitalization.characters,
          // inputFormatters: [
          // // Allows the card's printed spacing, e.g. "MH14 20110062821".
          // FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 \-]')),
          // LengthLimitingTextInputFormatter(20),
          // UpperCaseTextFormatter(),
          // ],
          // ),
          // // The licence check matches the profile date of birth.
          // if (profile != null && !profile.hasDateOfBirth) ...[
          // const SizedBox(height: 15),
          // KycTextField(
          // label: 'dob',
          // controller: profile.dateOfBirthController,
          // icon: Icons.calendar_today_outlined,
          // birthDate: true,
          // ),
          // const SizedBox(height: 5),
          // AppLocalizedText(
          // 'kyc_dob_for_licence'.tr(),
          // style: TextStyle(
          // fontSize: Fonts.sizeRegular,
          // color: colorRegularSubText,
          // ),
          // ),
          // ],
          // const SizedBox(height: 15),
          // KycUploadField(
          // label: 'driving_licence_photo_optional',
          // imageUrl: provider.existingFileUrl('drivingLicenceFile'),
          // fileName:
          // provider.existingFileName('drivingLicenceFile').isNotEmpty
          // ? provider.existingFileName('drivingLicenceFile')
          // : 'select_image'.tr(),
          // onSelected: provider.setDrivingLicenceFile,
          // ),
          // ],
          // ],
          // ],
          // ),
        ],
        // Manual tab commented out: PAN, licence, next of kin and terms were
        // only asked there. DigiLocker fetches the documents instead.
        // // PAN, licence and the rest are on the Manual tab only; the
        // // DigiLocker tab verifies Aadhaar, then shows Continue.
        // if (!digilocker) ...[
        // if (aadhaarStep) ...[
        // const SizedBox(height: 22),
        // Divider(height: 1, color: themed(0xFFEFEFEF)),
        // const SizedBox(height: 18),
        // ],
        // KycSectionTitle(
        // title:
        // (cards.isEmpty
        // ? 'kyc_licence_pan_details'
        // : 'kyc_complete_details')
        // .tr(),
        // ),
        // const SizedBox(height: 12),
        // // A stored PAN shows as a card above instead.
        // if (!provider.hasStoredDocument('pan')) ...[
        // KycTextField(
        // label: 'pan_number',
        // controller: provider.panNumberController,
        // lockedNote: provider.isPanVerified ? 'kyc_verified_tag' : null,
        // errorText: _showValidation ? provider.panErrorKey?.tr() : null,
        // onChanged: _refreshErrors,
        // textCapitalization: TextCapitalization.characters,
        // inputFormatters: [
        // FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
        // LengthLimitingTextInputFormatter(10),
        // UpperCaseTextFormatter(),
        // ],
        // ),
        // const SizedBox(height: 15),
        // ],
        // // A stored licence shows as a card above; one verified without a
        // // stored document shows its number, locked.
        // if (provider.hasStoredDocument('drivingLicence'))
        // ...[]
        // else if (provider.isLicenceDone) ...[
        // KycTextField(
        // label: 'driving_licence_no',
        // controller: provider.drivingLicenceNumberController,
        // lockedNote: 'kyc_verified_tag',
        // ),
        // const SizedBox(height: 15),
        // ] else ...[
        // KycUploadField(
        // label: 'driving_licence_photo',
        // imageUrl: provider.existingFileUrl('drivingLicenceFile'),
        // fileName:
        // provider.existingFileName('drivingLicenceFile').isNotEmpty
        // ? provider.existingFileName('drivingLicenceFile')
        // : 'select_image'.tr(),
        // onSelected: provider.setDrivingLicenceFile,
        // errorText:
        // _showValidation &&
        // provider.drivingLicencePhotoErrorKey != null
        // ? 'field_required'.tr()
        // : null,
        // ),
        // const SizedBox(height: 15),
        // KycTextField(
        // label: 'driving_licence_no',
        // controller: provider.drivingLicenceNumberController,
        // lockedNote: provider.isLicenceVerified
        // ? 'kyc_verified_tag'
        // : null,
        // errorText: _showValidation
        // ? provider.drivingLicenceErrorKey?.tr()
        // : null,
        // onChanged: _refreshErrors,
        // textCapitalization: TextCapitalization.characters,
        // inputFormatters: [
        // // Allows the card's printed spacing, e.g. "MH14 20110062821".
        // FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 \-]')),
        // LengthLimitingTextInputFormatter(20),
        // UpperCaseTextFormatter(),
        // ],
        // ),
        // const SizedBox(height: 15),
        // KycTextField(
        // label: 'driving_licence_expiry',
        // controller: provider.drivingLicenceExpiryController,
        // lockedNote: provider.isLicenceVerified
        // ? 'kyc_verified_tag'
        // : null,
        // icon: Icons.calendar_today_outlined,
        // futureDateOnly: true,
        // errorText: _showValidation
        // ? provider.drivingLicenceExpiryErrorKey?.tr()
        // : null,
        // onChanged: _refreshErrors,
        // ),
        // const SizedBox(height: 15),
        // ],
        // KycTextField(
        // label: 'next_kin_name',
        // controller: provider.nextOfKinNameController,
        // ),
        // const SizedBox(height: 15),
        // MovezoMobileNumberField(
        // label: 'next_kin_phone',
        // controller: provider.nextOfKinPhoneController,
        // ),
        // const SizedBox(height: 15),
        // Row(
        // children: [
        // SizedBox(
        // width: 16,
        // height: 16,
        // child: Checkbox(
        // value: provider.termsAccepted,
        // onChanged: provider.isLoading
        // ? null
        // : (value) => provider.setTermsAccepted(value ?? false),
        // activeColor: colorsecondary,
        // ),
        // ),
        // const SizedBox(width: 7),
        // AppLocalizedText(
        // 'terms_conditions'.tr(),
        // style: const TextStyle(fontSize: Fonts.sizeRegular),
        // ),
        // ],
        // ),
        // ],
      ],
    );
  }

  /// Fully verified KYC: a read-only summary, nothing to edit. Onboarding
  /// moves on without saving; from Profile there is no button.
  Widget _verifiedPage(BuildContext context, KycProvider provider) {
    return KycFormPage(
      title: _isUpdate ? 'kyc_details' : 'kyc_onboarding',
      buttonLabel: 'next',
      showLogo: !_isUpdate,
      isLoading: provider.isLoading,
      onBack: provider.resetForm,
      showButton: !_isUpdate,
      onNext: () => _finish(context, provider),
      // Verified documents as ID cards only (Aadhaar, PAN, licence), as on
      // My Profile; nothing to edit.
      aboveCard: _VerifiedDocumentCards(provider: provider),
      children: const [],
    );
  }
}

/// Each verified document as an ID card, Aadhaar first, with masked numbers
/// only: the uploaded images are never shown again.
class _VerifiedDocumentCards extends StatelessWidget {
  const _VerifiedDocumentCards({required this.provider});
  final KycProvider provider;

  static bool _verified(KycProvider provider, String type) => switch (type) {
    'aadhaar' => provider.isAadhaarDone,
    'pan' => provider.isPanDone,
    _ => provider.isLicenceDone,
  };

  static bool any(KycProvider provider) => KycStoredDocument.types.any(
    (type) => _verified(provider, type) || provider.isUnderReview(type),
  );

  List<(String, String)> _details(String type) {
    final List<(String, String)> details = type == 'aadhaar'
        ? [('aadhaar_number', provider.maskedAadhaar)]
        : provider.documentCardDetails[type] ?? const [];
    return [
      for (final detail in maskedKycDetails(details))
        if (detail.$2.trim().isNotEmpty) detail,
    ];
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final type in KycStoredDocument.types)
        if (_verified(provider, type) || provider.isUnderReview(type)) ...[
          KycDetailsCard(
            type: type,
            details: _details(type),
            verified: !provider.isUnderReview(type),
            pending: provider.isUnderReview(type),
          ),
          const SizedBox(height: 12),
        ],
    ],
  );
}

/// All documents are in and an admin is reviewing some of them.
class _AwaitingReviewNote extends StatelessWidget {
  const _AwaitingReviewNote();

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('kyc-awaiting-review'),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: themed(0xFFFFF4E5),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: themed(0xFFF2C46D)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.hourglass_top_rounded, color: Colors.orange.shade800),
        const SizedBox(width: 10),
        Expanded(
          child: AppLocalizedText(
            'kyc_awaiting_review'.tr(),
            style: TextStyle(height: 1.4, color: colorregulartext),
          ),
        ),
      ],
    ),
  );
}

/// Dims and blocks its child until the driver has given consent.
class _ConsentGate extends StatelessWidget {
  const _ConsentGate({required this.open, required this.child});
  final bool open;
  final Widget child;

  @override
  Widget build(BuildContext context) => AbsorbPointer(
    absorbing: !open,
    child: Opacity(opacity: open ? 1 : 0.5, child: child),
  );
}
