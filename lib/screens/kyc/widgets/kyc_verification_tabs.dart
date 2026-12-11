import 'kyc_requirements_notice.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/widgets/app_localized_text.dart';
import '../provider/kyc_provider.dart';
import 'kyc_form_components.dart';
import 'manual_kyc_documents.dart';
import 'surepass_kyc_panel.dart';

/// Manual / DigiLocker tabs for the KYC documents still missing, shown on
/// My Profile under KYC Details.
///
/// - Manual: every missing document's fields and file, one Submit that
///   calls the 3 verify APIs. Sent documents are Pending until an admin
///   approves them, then Verified.
/// - DigiLocker: the DigiLocker flow. Whatever it doesn't share (e.g. PAN
///   or licence) is left for the Manual tab.
///
/// Once the driver has verified a document with DigiLocker, there are no
/// tabs: the rest must be uploaded manually.
///
/// Verified and pending documents are shown as cards by the parent, so the
/// tabs only ask for what is left.
class KycVerificationTabs extends StatefulWidget {
  const KycVerificationTabs({super.key, this.onChanged});

  /// After a manual submit or a DigiLocker status change.
  final VoidCallback? onChanged;

  @override
  State<KycVerificationTabs> createState() => _KycVerificationTabsState();
}

class _KycVerificationTabsState extends State<KycVerificationTabs> {
  /// 0 = Manual, 1 = DigiLocker.
  int _method = 0;

  /// Bumped to make the DigiLocker panel open DigiLocker.
  int _digilockerStart = 0;

  static List<String> _missing(KycProvider kyc) => [
    if (!kyc.isSubmitted('aadhaar')) 'aadhaar',
    if (!kyc.isSubmitted('pan')) 'pan',
    if (!kyc.isSubmitted('drivingLicence')) 'driving_licence',
  ];

  @override
  Widget build(BuildContext context) {
    final kyc = context.watch<KycProvider>();
    // DigiLocker already used: Manual is compulsory for the rest.
    if (kyc.usedDigilocker) {
      return Column(
        key: const ValueKey('profile-kyc-manual-only'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KycPendingNotice(documents: KycPendingNotice.names(_missing(kyc))),
          const SizedBox(height: 12),
          KycSectionTitle(
            title: 'kyc_manual_title'.tr(),
            description: 'kyc_manual_upload_desc'.tr(),
          ),
          const SizedBox(height: 12),
          ManualKycDocuments(onChanged: widget.onChanged),
        ],
      );
    }
    final manual = _method == 0;
    final missing = _missing(kyc);
    return Column(
      key: const ValueKey('profile-kyc-tabs'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KycMethodTabs(
          key: const ValueKey('kyc-method-tabs'),
          selectedIndex: _method,
          labels: ['kyc_method_manual'.tr(), 'kyc_method_digilocker'.tr()],
          icons: const [Icons.upload_file_outlined, Icons.shield_outlined],
          onChanged: (index) => setState(() {
            // Choosing DigiLocker goes straight to DigiLocker.
            if (index == 1 && _method != 1 && !kyc.isAadhaarDone) {
              _digilockerStart++;
            }
            _method = index;
          }),
        ),
        const SizedBox(height: 16),
        const KycRequirementsNotice(),
        // Both tabs stay alive so picked files and the DigiLocker status
        // survive switching back and forth.
        Visibility(
          visible: manual,
          maintainState: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KycSectionTitle(
                title: 'kyc_manual_title'.tr(),
                description: 'kyc_manual_upload_desc'.tr(),
              ),
              const SizedBox(height: 12),
              ManualKycDocuments(onChanged: widget.onChanged),
            ],
          ),
        ),
        if (!manual && !kyc.isAadhaarDone) ...[
          KycSectionTitle(
            title: 'kyc_aadhaar_card'.tr(),
            description: 'kyc_digilocker_optional_desc'.tr(),
          ),
          const SizedBox(height: 12),
        ],
        Visibility(
          visible: !manual && !kyc.isAadhaarDone,
          maintainState: true,
          child: SurepassKycPanel(
            savedKyc: kyc.hasExistingKyc,
            disabled: kyc.isLoading,
            onVerifiedChanged: kyc.setAadhaarVerifiedByDigilocker,
            onStatusChanged: (status) {
              kyc.applyKycStatus(status);
              // DigiLocker may have stored a document since.
              kyc.loadStoredDocuments();
              widget.onChanged?.call();
            },
            startRequest: _digilockerStart,
            showLicenceCheck: false,
          ),
        ),
        // DigiLocker gave Aadhaar but not the PAN or licence: those are
        // entered on the Manual tab.
        if (!manual && kyc.isAadhaarDone && missing.isNotEmpty) ...[
          KycPendingNotice(documents: KycPendingNotice.names(missing)),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const ValueKey('kyc-upload-manually'),
            onPressed: () => setState(() => _method = 0),
            icon: const Icon(Icons.upload_file_outlined, size: 18),
            label: AppLocalizedText('kyc_upload_manually'.tr()),
          ),
        ],
      ],
    );
  }
}
