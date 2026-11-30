import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../profile/provider/profile_provider.dart';
import '../provider/kyc_provider.dart';
import 'kyc_form_components.dart';
import 'licence_class_picker.dart';

/// Saves the typed PAN / licence number (PATCH /users/me/kyc) and verifies
/// each (POST pan/verify, driving-license/verify). Licence verification
/// matches the profile date of birth, saved first when missing.
///
/// Returns null on success, else a translation key or the server's message.
Future<String?> verifyManualIdentity(
  KycProvider kyc,
  ProfileProvider? profile,
) async {
  final wantsPan = kyc.wantsManualPan;
  final wantsLicence = kyc.wantsManualLicence;
  if (kyc.manualIdentityErrorKey case final formatError?) return formatError;
  if (wantsLicence && profile != null && !profile.hasDateOfBirth) {
    if (profile.dateOfBirthController.text.trim().isEmpty) {
      return 'kyc_dob_required';
    }
    if (profile.dateOfBirthErrorKey() case final dobError?) return dobError;
    if (!await profile.saveDateOfBirth()) {
      return profile.errorMessage ?? 'network_error';
    }
  }
  if (!await kyc.saveManualIdentity()) {
    return kyc.errorMessage ?? 'network_error';
  }
  if (wantsPan) {
    await kyc.verifyPan();
    if (!kyc.isPanVerified) {
      return kyc.panVerificationError ?? 'pan_verify_failed';
    }
  }
  if (wantsLicence) {
    await kyc.verifyDrivingLicence();
    if (!kyc.isLicenceVerified) {
      return kyc.licenceVerificationError ?? 'licence_verify_failed';
    }
  }
  await kyc.refreshKycStatus();
  return null;
}

/// PAN / licence number fields (and the date of birth when the profile has
/// none) for documents DigiLocker didn't share, with Submit. Used on My
/// Profile; loads the saved KYC so verified documents aren't asked again.
class ManualIdentityForm extends StatefulWidget {
  const ManualIdentityForm({super.key, this.onVerified});

  /// After everything typed was saved and verified.
  final VoidCallback? onVerified;

  @override
  State<ManualIdentityForm> createState() => _ManualIdentityFormState();
}

class _ManualIdentityFormState extends State<ManualIdentityForm> {
  bool _submitted = false;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final kyc = context.read<KycProvider>();
      kyc.loadKyc();
      kyc.loadStoredDocuments();
    });
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final kyc = context.read<KycProvider>();
    setState(() {
      _submitted = true;
      _error = null;
    });
    if (!kyc.wantsManualPan && !kyc.wantsManualLicence) {
      setState(() => _error = 'kyc_manual_enter_numbers');
      return;
    }
    setState(() => _sending = true);
    final error = await verifyManualIdentity(
      kyc,
      context.read<ProfileProvider?>(),
    );
    if (!mounted) return;
    setState(() {
      _sending = false;
      _error = error;
    });
    if (error != null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: AppLocalizedText('kyc_manual_verified'.tr()),
          behavior: SnackBarBehavior.floating,
        ),
      );
    widget.onVerified?.call();
  }

  @override
  Widget build(BuildContext context) {
    final kyc = context.watch<KycProvider>();
    final profile = context.watch<ProfileProvider?>();
    if (kyc.isPanDone && kyc.isLicenceDone) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('manual-identity-form'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!kyc.isPanDone) ...[
          KycTextField(
            label: 'pan_number',
            controller: kyc.panNumberController,
            errorText: _submitted && kyc.wantsManualPan
                ? kyc.panErrorKey?.tr()
                : null,
            onChanged: (_) => setState(() => _error = null),
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
              LengthLimitingTextInputFormatter(10),
              UpperCaseTextFormatter(),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (!kyc.isLicenceDone) ...[
          KycTextField(
            label: 'driving_licence_no',
            controller: kyc.drivingLicenceNumberController,
            errorText: _submitted && kyc.wantsManualLicence
                ? kyc.drivingLicenceErrorKey?.tr()
                : null,
            onChanged: (_) => setState(() => _error = null),
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [
              // Allows the card's printed spacing, e.g. "MH14 20110062821".
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 \-]')),
              LengthLimitingTextInputFormatter(20),
              UpperCaseTextFormatter(),
            ],
          ),
          const SizedBox(height: 12),
          LicenceClassPicker(
            errorText: _submitted && kyc.wantsManualLicence
                ? kyc.drivingLicenceTypesErrorKey?.tr()
                : null,
            onChanged: () => setState(() => _error = null),
          ),
          // The licence check matches the profile date of birth.
          if (profile != null && !profile.hasDateOfBirth) ...[
            const SizedBox(height: 12),
            KycTextField(
              label: 'dob',
              controller: profile.dateOfBirthController,
              icon: Icons.calendar_today_outlined,
              birthDate: true,
            ),
            const SizedBox(height: 5),
            AppLocalizedText(
              'kyc_dob_for_licence'.tr(),
              style: TextStyle(
                fontSize: Fonts.sizeRegular,
                color: colorRegularSubText,
              ),
            ),
          ],
          const SizedBox(height: 12),
        ],
        if (_error != null) ...[
          AppLocalizedText(
            _error!.tr(),
            style: TextStyle(fontSize: Fonts.sizeRegular, color: error),
          ),
          const SizedBox(height: 10),
        ],
        MovezoPrimaryButton(
          key: const ValueKey('manual-identity-submit'),
          label: 'submit'.tr(),
          loading: _sending,
          onPressed: _sending ? null : _submit,
        ),
      ],
    );
  }
}
