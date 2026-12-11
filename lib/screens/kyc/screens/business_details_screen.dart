import '../../../core/utils/aadhaar_details.dart';
import '../../../core/services/surepass_kyc_service.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/routes/app_navigator.dart';
import '../../../core/routes/app_pages.dart';
import '../provider/business_details_provider.dart';
import '../widgets/kyc_form_components.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/constants/color_constant.dart';
import '../../../core/widgets/movezo_result_sheet.dart';

class BusinessDetailsScreen extends StatefulWidget {
  const BusinessDetailsScreen({super.key, this.isOnboarding = false});

  final bool isOnboarding;

  @override
  State<BusinessDetailsScreen> createState() => _BusinessDetailsScreenState();
}

class _BusinessDetailsScreenState extends State<BusinessDetailsScreen> {
  bool _showValidation = false;
  String? _formError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final provider = context.read<BusinessDetailsProvider>();
    final loaded = await provider.load();
    if (!mounted) return;
    if (loaded) return _fillAddressFromAadhaar(provider);
    setState(() {
      _formError = (provider.errorMessage ?? 'network_error').tr();
    });
  }

  /// Sign-up only: starts the address with the verified Aadhaar one. It is
  /// saved only when the driver submits.
  Future<void> _fillAddressFromAadhaar(BusinessDetailsProvider provider) async {
    final field = provider.shippingAddressController;
    if (!widget.isOnboarding || field.text.isNotEmpty) return;
    try {
      final aadhaar = AadhaarDetails.fromXml(
        await SurepassKycService().downloadAadhaar(),
      );
      if (mounted && field.text.isEmpty) field.text = aadhaar.address;
    } catch (_) {
      // No DigiLocker Aadhaar (manual KYC): the driver types it.
    }
  }

  void _onChanged(String _) {
    if (!_showValidation && _formError == null) return;
    setState(() => _formError = null);
  }

  Future<void> _submit(
    BuildContext context,
    BusinessDetailsProvider provider,
  ) async {
    setState(() {
      _showValidation = true;
      _formError = null;
    });
    if (provider.validationErrorKey != null) return;
    final success = await provider.submit();
    if (!context.mounted) return;
    if (!success) {
      setState(() {
        _formError = (provider.errorMessage ?? 'network_error').tr();
      });
      return;
    }
    if (widget.isOnboarding) {
      await _finishOnboarding(context, provider);
    } else {
      Navigator.pop(context, true);
    }
  }

  /// Last onboarding step, filled in or skipped: KYC now goes to review.
  Future<void> _finishOnboarding(
    BuildContext context,
    BusinessDetailsProvider provider,
  ) async {
    provider.resetForm();
    await showMovezoResultSheet(
      context,
      icon: Icons.hourglass_top_rounded,
      iconColor: colorsecondary,
      title: 'kyc_review_wait_title',
      buttonLabel: 'kyc_review_wait_button',
    );
    if (!context.mounted) return;
    AppNavigator.pushAndRemoveUntil(context, Routes.driverHome);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<BusinessDetailsProvider>();
    return KycFormPage(
      title: 'business_details',
      subtitle: 'business_details_subtitle',
      showLogo: widget.isOnboarding,
      isLoading: provider.isLoading,
      errorText: _formError,
      buttonLabel: provider.hasExistingDetails ? 'save_changes' : 'submit',
      onBack: provider.resetForm,
      onNext: () => _submit(context, provider),
      // Optional during sign-up; it can be added later from Profile.
      onSkip: widget.isOnboarding && !provider.isLoading
          ? () => _finishOnboarding(context, provider)
          : null,
      children: [
        KycTextField(
          label: 'company_trade_name',
          controller: provider.businessNameController,
          errorText: _showValidation
              ? provider.businessNameErrorKey?.tr()
              : null,
          onChanged: _onChanged,
        ),
        const SizedBox(height: 15),
        KycTextField(
          label: 'gstin',
          controller: provider.gstinController,
          verified: provider.isGstinVerified,
          errorText: _showValidation ? provider.gstinErrorKey?.tr() : null,
          onChanged: _onChanged,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
            LengthLimitingTextInputFormatter(15),
            UpperCaseTextFormatter(),
          ],
        ),
        const SizedBox(height: 15),
        // Verified: a badge with the registered name instead of the button.
        if (provider.isGstinVerified)
          _GstinVerifiedBadge(name: provider.gstVerifiedName)
        else ...[
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              key: const ValueKey('verify-gstin-button'),
              onPressed: provider.isLoading || provider.isGstinVerified
                  ? null
                  : () async {
                      FocusScope.of(context).unfocus();
                      await provider.verifyGstin();
                    },
              icon: provider.isVerifyingGstin
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      provider.isGstinVerified
                          ? Icons.verified
                          : Icons.verified_outlined,
                      size: 18,
                    ),
              label: Text(
                (provider.isVerifyingGstin
                        ? 'gst_verifying'
                        : provider.isGstinVerified
                        ? 'gst_verified_button'
                        : 'gst_verify_button')
                    .tr(),
              ),
            ),
          ),
          if (provider.gstVerificationError != null)
            Text(
              provider.gstVerificationError!.tr(),
              style: const TextStyle(color: Colors.red),
            ),
          if (provider.gstVerificationStatus != null)
            Text(
              'gst_result_${provider.gstVerificationStatus}'.tr(),
              style: TextStyle(
                color: provider.isGstinVerified
                    ? Colors.green.shade700
                    : Colors.orange.shade800,
              ),
            ),
          if (provider.gstVerifiedName != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'gst_registered_name'.tr(
                  namedArgs: {'name': provider.gstVerifiedName!},
                ),
              ),
            ),
        ],
        const SizedBox(height: 15),
        KycTextField(
          label: 'msme_udyam_no_optional',
          controller: provider.msmeController,
          errorText: _showValidation ? provider.msmeErrorKey?.tr() : null,
          onChanged: _onChanged,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9-]')),
            LengthLimitingTextInputFormatter(19),
            UpperCaseTextFormatter(),
          ],
        ),
        const SizedBox(height: 15),
        KycTextField(
          label: 'shipping_address',
          controller: provider.shippingAddressController,
          maxLines: 3,
          errorText: _showValidation
              ? provider.shippingAddressErrorKey?.tr()
              : null,
          onChanged: _onChanged,
        ),
      ],
    );
  }
}

/// "GSTIN verified" with the registered business name from Surepass.
class _GstinVerifiedBadge extends StatelessWidget {
  const _GstinVerifiedBadge({this.name});
  final String? name;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('gstin-verified-badge'),
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: themed(0xFFE3F6E5),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: colorGreen.withValues(alpha: 0.4)),
    ),
    child: Row(
      children: [
        Icon(Icons.verified_rounded, color: colorGreen, size: 22),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLocalizedText(
                'gst_verified_button'.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w700,
                  color: colorGreen,
                ),
              ),
              if (name != null && name!.isNotEmpty) ...[
                const SizedBox(height: 2),
                AppLocalizedText(
                  'gst_registered_name'.tr(namedArgs: {'name': name!}),
                  translate: false,
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    color: colorregulartext,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}
