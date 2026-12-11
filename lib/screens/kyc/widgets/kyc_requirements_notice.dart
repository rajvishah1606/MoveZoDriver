import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_text_styles.dart';
import '../../../core/constants/color_constant.dart';
import '../../../core/constants/design_metrics.dart';
import '../provider/kyc_provider.dart';

/// What the server still needs before it approves the KYC
/// (`kycCompletion.missingRequirements`), with the licence number and expiry
/// entered here. When nothing is missing but it is still not approved, says
/// so and offers to check again. Empty otherwise.
class KycRequirementsNotice extends StatefulWidget {
  const KycRequirementsNotice({super.key});

  @override
  State<KycRequirementsNotice> createState() => _KycRequirementsNoticeState();
}

class _KycRequirementsNoticeState extends State<KycRequirementsNotice> {
  bool _busy = false;
  bool _failed = false;

  Future<void> _run(Future<bool> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final ok = await action();
    if (mounted) {
      setState(() {
        _busy = false;
        _failed = !ok;
      });
    }
  }

  Future<void> _pickExpiry(KycProvider kyc) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 365)),
      firstDate: now.add(const Duration(days: 1)),
      lastDate: DateTime(now.year + 40),
    );
    if (picked != null && mounted) {
      setState(
        () => kyc.drivingLicenceExpiryController.text = DateFormat(
          'dd/MM/yyyy',
        ).format(picked),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final kyc = context.watch<KycProvider>();
    final missing = kyc.missingRequirements;
    if (missing.isEmpty && !kyc.isAwaitingApproval) {
      return const SizedBox.shrink();
    }
    final number = missing.contains('driving_licence_number');
    final expiry = missing.contains('driving_licence_expiry_date');
    return Container(
      key: const ValueKey('kyc-requirements'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: vehicleSelectedCardColor,
        borderRadius: BorderRadius.circular(DesignMetrics.cardRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            (missing.isEmpty ? 'kyc_pending_support' : 'kyc_missing_title')
                .tr(),
            style: AppTextStyles.bold,
          ),
          for (final code in missing) ...[
            const SizedBox(height: 6),
            Text('• ${'kyc_missing_$code'.tr()}', style: AppTextStyles.regular),
          ],
          if (number)
            TextField(
              key: const ValueKey('kyc-missing-licence-number'),
              controller: kyc.drivingLicenceNumberController,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(labelText: 'kyc_card_dl_no'.tr()),
            ),
          if (expiry)
            TextField(
              key: const ValueKey('kyc-missing-licence-expiry'),
              controller: kyc.drivingLicenceExpiryController,
              readOnly: true,
              onTap: () => _pickExpiry(kyc),
              decoration: InputDecoration(
                labelText: 'kyc_card_valid_till'.tr(),
              ),
            ),
          if (_failed) ...[
            const SizedBox(height: 6),
            Text(
              (kyc.requirementError ?? 'network_error').tr(),
              style: AppTextStyles.regular.copyWith(color: error),
            ),
          ],
          TextButton(
            key: const ValueKey('kyc-requirements-action'),
            onPressed: _busy
                ? null
                : () => _run(
                    number || expiry
                        ? () => kyc.saveMissingLicenceDetails(
                            number: number,
                            expiry: expiry,
                          )
                        : kyc.refreshAggregateStatus,
                  ),
            child: Text((number || expiry ? 'save' : 'try_again').tr()),
          ),
        ],
      ),
    );
  }
}
