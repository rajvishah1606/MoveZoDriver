import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/widgets/in_app_camera.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/services/ifsc_lookup_service.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/movezo_mobile_number_field.dart';
import '../provider/bank_details_provider.dart';
import 'kyc_form_components.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';

/// Bank or UPI payout fields with their checks, shared by the onboarding
/// Bank Details step and Profile > Bank Details.
class PayoutAccountFields extends StatelessWidget {
  const PayoutAccountFields({
    super.key,
    required this.provider,
    required this.showValidation,
    this.onChanged,
    this.spacing = 15,
    this.showVerify = true,
    this.showChequePhoto = false,
  });

  final BankDetailsProvider provider;

  /// Inline errors appear after the first save attempt.
  final bool showValidation;
  final VoidCallback? onChanged;
  final double spacing;

  /// The separate Verify button; off where saving runs the verification.
  final bool showVerify;

  /// The optional cancelled cheque / passbook photo (Profile).
  final bool showChequePhoto;

  String? _error(String labelKey) {
    if (!showValidation) return null;
    return provider.fieldErrors[labelKey]?.tr(args: [labelKey.tr()]);
  }

  void _changed(String _) => onChanged?.call();

  /// Verified entries are locked until "Change" is tapped.
  String? get _lock => provider.isVerifiedLocked ? 'payout_verified' : null;

  Future<void> _verify(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final result = await provider.verify();
    if (!context.mounted) return;
    final String message;
    if (provider.firstError case (final key, final label)?) {
      message = key.tr(args: [label.tr()]);
      // Format errors also show under their fields.
      onChanged?.call();
    } else if (result == null || result.failed) {
      message = (provider.verifyError ?? 'payout_verify_failed').tr();
    } else {
      // Verified or pending: the card under the fields says which.
      return;
    }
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

  Widget _verifySection(BuildContext context) {
    final verification = provider.verification;
    if (verification != null && !verification.failed) {
      return _VerifiedCard(
        verification: verification,
        upi: provider.method == PayoutMethod.upi,
        checking: provider.isVerifying,
        onCheckStatus: provider.refreshVerification,
        onVerifyAgain: () => _verify(context),
        onChange: provider.clearVerification,
      );
    }
    return Align(
      alignment: Alignment.centerRight,
      child: OutlinedButton.icon(
        onPressed: provider.isVerifying ? null : () => _verify(context),
        icon: provider.isVerifying
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const AppIcon(CommonImages.verified, size: 16),
        label: AppLocalizedText(
          (provider.method == PayoutMethod.upi
                  ? 'verify_upi_id'
                  : 'verify_bank_account')
              .tr(),
        ),
      ),
    );
  }

  /// Common UPI handles (Google Pay's ok*, PhonePe's ybl/ibl/axl, Paytm).
  static const upiHandles = [
    'okicici',
    'okhdfcbank',
    'okaxis',
    'oksbi',
    'ybl',
    'ibl',
    'axl',
    'paytm',
  ];

  /// Keeps the typed name and puts [handle] after the `@`.
  void _applyHandle(String handle) {
    final controller = provider.upiIdController;
    final name = controller.text.split('@').first.trim();
    controller.text = '$name@$handle';
    // No name yet: leave the cursor before the @ for typing it.
    controller.selection = TextSelection.collapsed(
      offset: name.isEmpty ? 0 : controller.text.length,
    );
    onChanged?.call();
  }

  /// Handles matching what is typed after `@` (all before an `@` is typed).
  List<String> get _matchingHandles {
    final text = provider.upiIdController.text;
    final at = text.indexOf('@');
    if (at < 0) return upiHandles;
    final typed = text.substring(at + 1).toLowerCase();
    return upiHandles.where((handle) => handle.startsWith(typed)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final gap = SizedBox(height: spacing);
    if (provider.method == PayoutMethod.upi) {
      return Column(
        children: [
          // The registered phone is the login phone, read-only; typed only
          // if no login phone is saved.
          if (provider.loginPhone.isNotEmpty)
            KycTextField(
              key: const ValueKey('upi_registered_phone'),
              label: 'upi_registered_phone',
              controller: provider.mobileNumberController,
              lockedNote: 'upi_phone_from_login',
            )
          else ...[
            MovezoMobileNumberField(
              key: const ValueKey('upi_registered_phone'),
              label: 'upi_registered_phone',
              controller: provider.mobileNumberController,
              hasError: _error('upi_registered_phone') != null,
              onChanged: _changed,
            ),
            if (_error('upi_registered_phone') case final message?)
              _ErrorText(message),
          ],
          gap,
          KycTextField(
            key: const ValueKey('upi_id'),
            label: 'upi_id',
            lockedNote: _lock,
            controller: provider.upiIdController,
            keyboardType: TextInputType.emailAddress,
            errorText: _error('upi_id'),
            onChanged: _changed,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9.@_\-]')),
              LengthLimitingTextInputFormatter(256),
            ],
          ),
          if (_lock == null && _error('upi_id') == null) ...[
            const SizedBox(height: 5),
            Align(
              alignment: Alignment.centerLeft,
              child: AppLocalizedText(
                'upi_id_format_hint'.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  color: colorRegularSubText,
                ),
              ),
            ),
          ],
          if (_matchingHandles case final handles
              when handles.isNotEmpty && _lock == null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final handle in handles)
                  ActionChip(
                    label: Text('@$handle'),
                    labelStyle: TextStyle(
                      color: colorsecondary,
                      fontSize: Fonts.sizeRegular,
                      fontWeight: FontWeight.w600,
                    ),
                    backgroundColor: vehicleSelectedCardColor,
                    side: BorderSide(
                      color: colorsecondary.withValues(alpha: 0.25),
                    ),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _applyHandle(handle),
                  ),
              ],
            ),
          ],
          if (showVerify) ...[
            const SizedBox(height: 10),
            _verifySection(context),
          ],
        ],
      );
    }
    return Column(
      children: [
        KycTextField(
          key: const ValueKey('account_holder_name'),
          label: 'account_holder_name',
          lockedNote: _lock,
          controller: provider.accountHolderNameController,
          textCapitalization: TextCapitalization.words,
          errorText: _error('account_holder_name'),
          onChanged: _changed,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r"[A-Za-z .'\-]")),
            LengthLimitingTextInputFormatter(50),
          ],
        ),
        // The holder name must match the KYC name.
        if (provider.kycName.isNotEmpty && _lock == null) ...[
          const SizedBox(height: 5),
          Align(
            alignment: Alignment.centerLeft,
            child: AppLocalizedText(
              'account_holder_kyc_name'.tr(args: [provider.kycName]),
              style: TextStyle(
                fontSize: Fonts.sizeRegular,
                color: colorRegularSubText,
              ),
            ),
          ),
        ],
        gap,
        KycTextField(
          key: const ValueKey('account_no'),
          label: 'account_no',
          lockedNote: _lock,
          controller: provider.bankAccountNumberController,
          keyboardType: TextInputType.number,
          errorText: _error('account_no'),
          onChanged: _changed,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(18),
          ],
        ),
        gap,
        KycTextField(
          key: const ValueKey('confirm_account_no'),
          label: 'confirm_account_no',
          // Typed again, so a wrong number is not simply copied across.
          blockPaste: true,
          lockedNote: _lock,
          controller: provider.confirmAccountNumberController,
          keyboardType: TextInputType.number,
          errorText: _error('confirm_account_no'),
          onChanged: _changed,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(18),
          ],
        ),
        gap,
        KycTextField(
          key: const ValueKey('ifsc_code'),
          label: 'ifsc_code',
          lockedNote: _lock,
          controller: provider.ifscController,
          textCapitalization: TextCapitalization.characters,
          errorText: _error('ifsc_code'),
          onChanged: (value) {
            provider.onIfscChanged(value);
            _changed(value);
          },
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
            LengthLimitingTextInputFormatter(11),
            UpperCaseTextFormatter(),
          ],
        ),
        if (provider.isCheckingIfsc)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: LinearProgressIndicator(minHeight: 2),
          )
        else if (provider.ifscDetails case final details?)
          _IfscBranch(details: details),
        if (showChequePhoto && _lock == null) ...[
          gap,
          _ChequePhoto(provider: provider),
        ],
        if (showVerify) ...[
          const SizedBox(height: 10),
          _verifySection(context),
        ],
      ],
    );
  }
}

/// Optional cancelled cheque / passbook photo.
class _ChequePhoto extends StatelessWidget {
  const _ChequePhoto({required this.provider});
  final BankDetailsProvider provider;

  Future<void> _pick(BuildContext context) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: AppLocalizedText('camera'.tr()),
              onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: AppLocalizedText('gallery'.tr()),
              onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    if (!context.mounted) return;
    final photo = await pickPhoto(
      context,
      source,
      imageQuality: 70,
      maxWidth: 1600,
    );
    if (photo == null) return;
    if (await photo.length() > 10 * 1024 * 1024) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: AppLocalizedText('kyc_file_too_large_10mb'.tr())),
      );
      return;
    }
    provider.setChequePhoto(photo);
  }

  @override
  Widget build(BuildContext context) {
    final photo = provider.chequePhoto;
    return InkWell(
      key: const ValueKey('cheque-photo'),
      onTap: () => _pick(context),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: themed(0xFFE0E0E0)),
        ),
        child: Row(
          children: [
            Icon(
              photo == null
                  ? Icons.add_a_photo_outlined
                  : Icons.check_circle_rounded,
              color: photo == null ? colorsecondary : colorGreen,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppLocalizedText(
                    'cheque_photo'.tr(),
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular + 1,
                      fontWeight: FontWeight.w600,
                      color: colorregulartext,
                    ),
                  ),
                  AppLocalizedText(
                    photo?.name ?? 'cheque_photo_hint'.tr(),
                    translate: false,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular,
                      color: colorRegularSubText,
                    ),
                  ),
                ],
              ),
            ),
            if (photo != null)
              IconButton(
                tooltip: 'delete'.tr(),
                onPressed: () => provider.setChequePhoto(null),
                icon: Icon(Icons.close_rounded, color: colorDarkGrey),
              ),
          ],
        ),
      ),
    );
  }
}

class _IfscBranch extends StatelessWidget {
  const _IfscBranch({required this.details});
  final IfscDetails details;

  @override
  Widget build(BuildContext context) {
    final branch = [
      details.branch,
      details.city,
    ].whereType<String>().where((part) => part.isNotEmpty).join(', ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIcon(CommonImages.bank_Details, size: 16, color: colorGreen),
          const SizedBox(width: 6),
          Expanded(
            child: AppLocalizedText(
              branch.isEmpty ? details.bank : '${details.bank} · $branch',
              style: TextStyle(
                color: colorGreen,
                fontSize: Fonts.sizeRegular,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 5, 4, 0),
    child: Align(
      alignment: Alignment.centerLeft,
      child: AppLocalizedText(
        message,
        style: TextStyle(
          color: error,
          fontSize: Fonts.sizeRegular,
          height: 1.2,
        ),
      ),
    ),
  );
}

/// A verified bank account or UPI ID, with the name the bank has on record.
class _VerifiedCard extends StatelessWidget {
  const _VerifiedCard({
    required this.verification,
    required this.upi,
    required this.checking,
    required this.onCheckStatus,
    required this.onVerifyAgain,
    required this.onChange,
  });

  final PayoutVerification verification;
  final bool upi;
  final bool checking;
  final VoidCallback onCheckStatus;

  /// Pending only: starts the check again for the saved entry.
  final VoidCallback onVerifyAgain;

  /// Verified only: unlocks the fields.
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final pending = verification.pending;
    final name = verification.registeredName;
    // "Verified · Rahul Kumar" once the gateway returns the name.
    final title = pending
        ? 'payout_verification_pending'.tr()
        : name != null
        ? 'payout_verified_name'.tr(args: [name])
        : (upi ? 'upi_id_verified' : 'bank_account_verified').tr();
    // A name mismatch is still verified, but worth a second look.
    final mismatch = !pending && verification.nameMatch == false;
    final color = pending
        ? colorsecondary
        : mismatch
        ? Colors.orange.shade700
        : colorGreen;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              pending
                  ? Icons.hourglass_top_rounded
                  : mismatch
                  ? Icons.warning_amber_rounded
                  : Icons.verified_rounded,
              color: color,
              size: 20,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLocalizedText(
                  title,
                  style: TextStyle(
                    color: color,
                    fontSize: Fonts.sizeRegular + 1,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (pending && name != null) ...[
                  const SizedBox(height: 4),
                  AppLocalizedText(
                    'payout_registered_name'.tr(args: [name]),
                    style: const TextStyle(fontSize: Fonts.sizeRegular),
                  ),
                ],
                if (mismatch) ...[
                  const SizedBox(height: 4),
                  AppLocalizedText(
                    'payout_name_mismatch'.tr(),
                    style: TextStyle(color: color, fontSize: Fonts.sizeRegular),
                  ),
                ],
                if (pending) ...[
                  const SizedBox(height: 4),
                  AppLocalizedText(
                    'payout_verification_pending_desc'.tr(),
                    style: const TextStyle(fontSize: Fonts.sizeRegular),
                  ),
                ],
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (pending)
                TextButton(
                  onPressed: checking ? null : onCheckStatus,
                  child: checking
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : AppLocalizedText('payout_check_status'.tr()),
                ),
              if (pending)
                TextButton(
                  onPressed: checking ? null : onVerifyAgain,
                  child: AppLocalizedText('payout_verify_again'.tr()),
                )
              else
                TextButton(
                  onPressed: checking ? null : onChange,
                  child: AppLocalizedText('payout_change'.tr()),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
