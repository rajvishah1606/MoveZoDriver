import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../kyc/provider/bank_details_provider.dart';
import '../../kyc/widgets/kyc_form_components.dart';
import '../../kyc/widgets/payout_account_fields.dart';
import '../../profile/provider/profile_provider.dart';
import '../widgets/payout_change_otp_sheet.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';

class PayoutAccountScreen extends StatefulWidget {
  const PayoutAccountScreen({super.key});

  @override
  State<PayoutAccountScreen> createState() => _PayoutAccountScreenState();
}

class _PayoutAccountScreenState extends State<PayoutAccountScreen> {
  bool _editing = false;

  /// The selected tab (Bank / UPI), as on the KYC Manual / DigiLocker tabs.
  PayoutMethod _tab = PayoutMethod.bank;

  /// Inline field errors appear after the first save attempt.
  bool _showValidation = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final provider = context.read<BankDetailsProvider>();
    // The bank holder name must match the KYC name (not checked where no
    // profile is provided).
    try {
      provider.setKycName(context.read<ProfileProvider>().kycName);
    } on ProviderNotFoundException {
      // Keep the name check off.
    }
    await provider.loadAccount();
    if (!mounted) return;
    setState(() {
      _editing = false;
      _showValidation = false;
      // Opens on the saved (primary) method.
      if (_PayoutMethodTab.primaryOf(provider.accounts) case final primary?) {
        _tab = _PayoutMethodTab.methodOf(primary);
      }
      _syncForm(provider);
    });
    if (provider.errorMessage != null) {
      _message(provider.errorMessage!, false);
    }
  }

  Future<void> _save() async {
    final provider = context.read<BankDetailsProvider>();
    final validationMessage = _validationMessage(provider);
    if (validationMessage != null) {
      _message(validationMessage, false);
      return;
    }
    // Several accounts are allowed: saving adds one, nothing is replaced.
    final upi = provider.method == PayoutMethod.upi;
    final success = await provider.submit();
    if (!mounted) return;
    if (!success) {
      _message(provider.errorMessage ?? 'network_error'.tr(), false);
      return;
    }
    if (!upi) await provider.uploadChequePhoto();
    if (!mounted) return;
    setState(() {
      _editing = false;
      _showValidation = false;
    });
    // On save the account is verified (penny drop for a bank account):
    // pending, then verified (name matched) or failed with the reason.
    final state = await provider.verifySavedAccount(
      accountId: provider.lastSavedId,
    );
    if (!mounted) return;
    if (state?.verified == true) {
      _message((upi ? 'upi_id_verified' : 'bank_account_verified').tr(), true);
    } else if (state?.failed == true) {
      _message(
        state!.reason ?? (provider.verifyError ?? 'payout_verify_failed').tr(),
        false,
      );
    } else {
      _message('payout_saved_verifying'.tr(), true);
    }
    if (state == null) await provider.loadAccount();
  }

  /// DP-20: a saved payout account changes (edit, delete, replace) only
  /// after an OTP to the login phone, and not while a settlement is being
  /// paid out to it. Adding the first account needs neither.
  Future<bool> _confirmChange() async {
    final provider = context.read<BankDetailsProvider>();
    if (provider.accounts.isEmpty) return true;
    if (await provider.isSettlementInProgress()) {
      if (!mounted) return false;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: AppLocalizedText('payout_settlement_title'.tr()),
          content: AppLocalizedText('payout_settlement_body'.tr()),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: AppLocalizedText('ok'.tr()),
            ),
          ],
        ),
      );
      return false;
    }
    if (!mounted) return false;
    return PayoutChangeOtpSheet.show(context, provider);
  }

  String? _validationMessage(BankDetailsProvider provider) {
    setState(() => _showValidation = true);
    if (provider.firstError case (final key, final label)?) {
      return key.tr(args: [label.tr()]);
    }
    return null;
  }

  Future<void> _verifySaved(Map<String, dynamic> account) async {
    final provider = context.read<BankDetailsProvider>();
    final upi = account['method']?.toString().toLowerCase() == 'upi';
    final state = await provider.verifySavedAccount(
      accountId: BankDetailsProvider.accountIdOf(account),
    );
    if (!mounted) return;
    if (state == null || state.failed) {
      _message((provider.verifyError ?? 'payout_verify_failed').tr(), false);
    } else if (state.verified) {
      _message((upi ? 'upi_id_verified' : 'bank_account_verified').tr(), true);
    } else {
      _message('payout_verification_pending_desc'.tr(), true);
    }
  }

  /// A tab without a saved account shows its form straight away (no Add
  /// button); one with an account shows the account card.
  void _syncForm(BankDetailsProvider provider) {
    if (_hasSaved(provider)) {
      _editing = false;
      return;
    }
    if (_editing && provider.method == _tab) return;
    _openForm(provider);
  }

  /// The tab already has saved accounts (the form is "Add another").
  bool _hasSaved(BankDetailsProvider provider) => provider.accounts.any(
    (account) => _PayoutMethodTab.methodOf(account) == _tab,
  );

  /// An empty form for another account of this tab's method.
  void _openForm(BankDetailsProvider provider) {
    provider.startAddingAccount();
    provider.setMethod(_tab);
    if (_tab == PayoutMethod.bank) {
      provider.accountHolderNameController.text = provider.kycName;
    }
    _editing = true;
    _showValidation = false;
  }

  /// The driver picks the primary payout (weekly settlement goes to it).
  /// Saved account details can't be edited or deleted here. Like any payout
  /// change (DP-20), it needs the OTP and no settlement in progress.
  Future<void> _setPrimary(Map<String, dynamic> account) async {
    // Only a verified method can be primary.
    if (PayoutVerification.fromData(account)?.verified == false) {
      _message('payout_verify_before_primary'.tr(), false);
      return;
    }
    if (!await _confirmChange() || !mounted) return;
    final provider = context.read<BankDetailsProvider>();
    final success = await provider.setPrimary(account);
    if (!mounted) return;
    _message(
      success
          ? 'payout_primary_updated'.tr()
          : provider.errorMessage ?? 'network_error'.tr(),
      success,
    );
  }

  void _message(String message, bool success) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: AppLocalizedText(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: success
              ? Colors.green.shade700
              : Colors.red.shade700,
        ),
      );
  }

  /// Switching tabs leaves an unsaved form, as Cancel does.
  Future<void> _selectTab(BankDetailsProvider provider, int index) async {
    final method = PayoutMethod.values[index];
    if (method == _tab) return;
    // An unsaved form is left; the saved account is read again.
    if (_editing) await provider.loadAccount();
    if (!mounted) return;
    setState(() {
      _tab = method;
      _editing = false;
      _syncForm(provider);
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<BankDetailsProvider>();
    return Scaffold(
      backgroundColor: colorbackground,
      appBar: CommonAppBar(
        title: 'bank_details',
        subtitle: 'manage_bank_details',
        //actionIcon: _editing ? null : Icons.add_rounded,
        onActionTap: _editing
            ? null
            : () {
                provider.startAddingAccount();
                setState(() => _editing = true);
              },
      ),
      body: provider.isLoading && !provider.hasAccount
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(25, 20, 25, 32),
              child: Column(
                children: [
                  // Bank / UPI tabs, same design as the KYC tabs.
                  KycMethodTabs(
                    key: const ValueKey('payout-method-tabs'),
                    selectedIndex: _tab.index,
                    labels: ['bank_details'.tr(), 'upi_details'.tr()],
                    icons: const [
                      Icons.account_balance_outlined,
                      Icons.qr_code_rounded,
                    ],
                    onChanged: provider.isLoading
                        ? (_) {}
                        : (index) => _selectTab(provider, index),
                  ),
                  const SizedBox(height: 16),
                  if (!_editing)
                    _PayoutMethodTab(
                      method: _tab,
                      accounts: provider.accounts,
                      onSetPrimary: _setPrimary,
                      onAddAnother: () => setState(() => _openForm(provider)),
                      onVerify: _verifySaved,
                      verifying: provider.isVerifying,
                    ),
                  if (_editing)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colorSurface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: AbsorbPointer(
                        absorbing: !_editing,
                        child: PayoutAccountFields(
                          provider: provider,
                          showValidation: _showValidation,
                          onChanged: () => setState(() {}),
                          spacing: 12,
                          // Saving runs the verification.
                          showVerify: false,
                          showChequePhoto: true,
                        ),
                      ),
                    ),
                  if (_editing) ...[
                    const SizedBox(height: 24),
                    MovezoPrimaryButton(
                      label: (provider.isLoading ? 'please_wait' : 'submit')
                          .tr(),
                      onPressed: provider.isLoading ? null : _save,
                    ),
                    // Adding another: back to the saved accounts.
                    if (_hasSaved(provider)) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: OutlinedButton(
                          key: const ValueKey('payout-add-cancel'),
                          onPressed: provider.isLoading
                              ? null
                              : () async {
                                  await provider.loadAccount();
                                  if (mounted) {
                                    setState(() => _editing = false);
                                  }
                                },
                          child: AppLocalizedText('cancel'.tr()),
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
    );
  }
}

/// One tab's payout method (DP-21): every saved account of it as a card,
/// with a "Primary payout" radio (one primary across all methods; weekly
/// settlement goes to it), then "+ Add another".
class _PayoutMethodTab extends StatelessWidget {
  const _PayoutMethodTab({
    required this.method,
    required this.accounts,
    required this.onSetPrimary,
    required this.onAddAnother,
    required this.onVerify,
    required this.verifying,
  });

  final PayoutMethod method;

  /// "+ Add another bank account / UPI ID" under the list.
  final VoidCallback onAddAnother;
  final List<Map<String, dynamic>> accounts;

  /// Saved details are read-only; the driver can only make one primary.
  final ValueChanged<Map<String, dynamic>> onSetPrimary;

  /// Shown on accounts that are not verified yet (pending or failed).
  final ValueChanged<Map<String, dynamic>> onVerify;
  final bool verifying;

  static PayoutMethod methodOf(Map<String, dynamic> account) =>
      account['method']?.toString().toLowerCase() == 'upi'
      ? PayoutMethod.upi
      : PayoutMethod.bank;

  /// The primary account: the one marked primary, else the only/first one.
  static Map<String, dynamic>? primaryOf(List<Map<String, dynamic>> accounts) =>
      accounts
          .where(
            (account) =>
                account['isPrimary'] == true || account['primary'] == true,
          )
          .firstOrNull ??
      accounts.firstOrNull;

  @override
  Widget build(BuildContext context) {
    final primary = primaryOf(accounts);
    final saved = accounts.where((account) => methodOf(account) == method);
    if (saved.isEmpty) {
      // No Add button: the screen shows this tab's form instead.
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final account in saved)
          _SavedMethod(
            key: ObjectKey(account),
            account: account,
            primary: identical(account, primary),
            onSetPrimary: () => onSetPrimary(account),
            onVerify: () => onVerify(account),
            verifying: verifying,
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: ValueKey(
              'payout-add-another-${method == PayoutMethod.upi ? 'upi' : 'bank'}',
            ),
            onPressed: onAddAnother,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: AppLocalizedText(
              (method == PayoutMethod.upi
                      ? 'payout_add_another_upi'
                      : 'payout_add_another_bank')
                  .tr(),
            ),
          ),
        ),
      ],
    );
  }
}

class _SavedMethod extends StatelessWidget {
  const _SavedMethod({
    super.key,
    required this.account,
    required this.primary,
    required this.onSetPrimary,
    required this.onVerify,
    required this.verifying,
  });

  final Map<String, dynamic> account;
  final bool primary;
  final VoidCallback onSetPrimary;
  final VoidCallback onVerify;
  final bool verifying;

  String _text(dynamic value, [String fallback = '—']) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }

  /// "XXXX XXXX 2345": only the last four digits are shown.
  static String _masked(dynamic value) {
    final digits = value?.toString().replaceAll(RegExp(r'\D'), '') ?? '';
    if (digits.length < 4) return digits;
    return 'XXXX XXXX ${digits.substring(digits.length - 4)}';
  }

  @override
  Widget build(BuildContext context) {
    final upi = _PayoutMethodTab.methodOf(account) == PayoutMethod.upi;
    final state = PayoutVerification.fromData(account);
    final name = state?.registeredName;
    final (statusText, statusColor) = state == null
        ? (null, null)
        : state.verified
        ? (
            name == null
                ? 'payout_status_verified'.tr()
                : 'payout_verified_name'.tr(args: [name]),
            colorGreen,
          )
        : state.failed
        ? (
            state.reason == null
                ? 'payout_status_failed'.tr()
                : 'payout_status_failed_reason'.tr(args: [state.reason!]),
            Colors.red.shade700,
          )
        : ('payout_status_pending'.tr(), Colors.orange.shade700);
    return Container(
      key: ValueKey('payout-method-${upi ? 'upi' : 'bank'}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(6, 10, 4, 12),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: primary ? colorsecondary : themed(0xFFE7E7E7),
          width: primary ? 1.4 : 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // DP-21: the primary payout; tapping the radio sets it.
          InkWell(
            onTap: primary ? null : onSetPrimary,
            customBorder: const CircleBorder(),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 0),
              child: Icon(
                primary
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                key: ValueKey('payout-primary-${upi ? 'upi' : 'bank'}'),
                color: primary ? colorsecondary : colorDarkGrey,
                size: 22,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      upi
                          ? Icons.qr_code_rounded
                          : Icons.account_balance_outlined,
                      size: 16,
                      color: colorsecondary,
                    ),
                    const SizedBox(width: 5),
                    AppLocalizedText(
                      (upi ? 'upi_details' : 'bank_account').tr(),
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular,
                        color: colorRegularSubText,
                      ),
                    ),
                    if (primary) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colorsecondary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: AppLocalizedText(
                          'payout_primary'.tr(),
                          style: TextStyle(
                            fontSize: Fonts.sizeRegular - 1,
                            fontWeight: FontWeight.w700,
                            color: colorsecondary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                AppLocalizedText(
                  upi
                      ? _text(account['upiId'])
                      : _text(account['accountHolderName']),
                  translate: false,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                    fontSize: Fonts.sizeBold,
                  ),
                ),
                const SizedBox(height: 2),
                AppLocalizedText(
                  upi
                      ? _text(account['mobileNumber'])
                      : '${_masked(account['bankAccountNumber'])} · '
                            '${_text(account['ifsc'])}',
                  translate: false,
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    color: colorregulartext,
                  ),
                ),
                if (statusText != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        state!.verified
                            ? Icons.verified_rounded
                            : state.failed
                            ? Icons.error_outline_rounded
                            : Icons.hourglass_top_rounded,
                        size: 14,
                        color: statusColor,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: AppLocalizedText(
                          statusText,
                          translate: false,
                          style: TextStyle(
                            fontSize: Fonts.sizeRegular,
                            fontWeight: FontWeight.w700,
                            color: statusColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (!primary && state?.verified != false) ...[
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    key: ValueKey('payout-set-primary-${upi ? 'upi' : 'bank'}'),
                    onPressed: onSetPrimary,
                    style: FilledButton.styleFrom(
                      backgroundColor: colorsecondary,
                      foregroundColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.star_outline_rounded, size: 16),
                    label: AppLocalizedText('payout_set_primary'.tr()),
                  ),
                ],
                if (state?.verified != true) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: verifying ? null : onVerify,
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: verifying
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const AppIcon(CommonImages.verified, size: 16),
                    label: AppLocalizedText(
                      (upi ? 'verify_upi_id' : 'verify_bank_account').tr(),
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
}
