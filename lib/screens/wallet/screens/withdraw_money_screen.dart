import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../../core/widgets/movezo_result_sheet.dart';
import '../models/wallet_models.dart';
import '../provider/wallet_provider.dart';
import '../widgets/wallet_components.dart';
import 'outstanding_dues_screen.dart';
import '../../payout/screens/payout_account_screen.dart';
import '../../driver/job_lock.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';

/// Transfer part of the balance to a payout account.
class WithdrawMoneyScreen extends StatefulWidget {
  const WithdrawMoneyScreen({super.key});

  /// Quick amounts under the field.
  static const presets = [250, 500, 750, 1000, 1350];

  @override
  State<WithdrawMoneyScreen> createState() => _WithdrawMoneyScreenState();
}

class _WithdrawMoneyScreenState extends State<WithdrawMoneyScreen> {
  final _amount = TextEditingController();

  /// The selected payout account; the primary (listed first) to start.
  int _account = 0;

  static IconData _iconOf(PayoutDestination account) =>
      account.isUpi ? Icons.qr_code_rounded : Icons.account_balance_rounded;

  /// "Change": every saved payout account to pick from, and a way to add
  /// another (Profile → Bank Details).
  Future<void> _pickAccount() async {
    final provider = context.read<WalletProvider>();
    final picked = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: colorSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        final accounts = provider.payoutAccounts;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppLocalizedText(
                  'wallet_payout_accounts'.tr(),
                  style: TextStyle(
                    fontSize: Fonts.sizeBold + 2,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
                const SizedBox(height: 14),
                for (final (i, account) in accounts.indexed) ...[
                  WalletOptionTile(
                    key: ValueKey('withdraw-account-$i'),
                    icon: _iconOf(account),
                    title: account.name,
                    subtitle: account.isPrimary
                        ? '${account.masked} • ${'payout_primary'.tr()}'
                        : account.masked,
                    selected: i == _account,
                    onTap: () => Navigator.pop(sheetContext, i),
                  ),
                  const SizedBox(height: 8),
                ],
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const ValueKey('withdraw-add-account'),
                    onPressed: () => Navigator.pop(sheetContext, 'add'),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: AppLocalizedText('wallet_add_payout_account'.tr()),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted) return;
    if (picked is int) {
      setState(() => _account = picked);
    } else if (picked == 'add') {
      if (JobLock.blocks(context)) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const PayoutAccountScreen()),
      );
      if (!mounted) return;
      await provider.loadPayoutAccounts();
      if (mounted) setState(() => _account = 0);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final provider = context.read<WalletProvider>();
      await provider.loadPayoutAccounts();
      // Start at the minimum, as the design does.
      final minimum = provider.summary?.minWithdrawal;
      if (mounted && _amount.text.isEmpty && minimum != null) {
        setState(() => _amount.text = '$minimum');
      }
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  num get _value => num.tryParse(_amount.text.trim()) ?? 0;

  /// [_account], kept in range when the accounts reload.
  int _selected(List<PayoutDestination> accounts) =>
      _account < accounts.length ? _account : 0;

  bool _showError = false;

  String? _errorText(WalletSummary summary) {
    final key = _showError ? _error(summary) : null;
    return key?.tr(
      args: [
        formatRupees(
          key == 'wallet_withdraw_min'
              ? summary.minWithdrawal
              : summary.availableBalance,
        ),
      ],
    );
  }

  /// Error key, or null when the amount can be withdrawn.
  String? _error(WalletSummary summary) {
    if (_value < summary.minWithdrawal) return 'wallet_withdraw_min';
    if (_value > summary.availableBalance) return 'wallet_withdraw_max';
    return null;
  }

  Future<void> _continue(WalletSummary summary, PayoutDestination to) async {
    // The error shows below the amount field.
    setState(() => _showError = true);
    if (_error(summary) != null) return;
    final amount = _value;
    final provider = context.read<WalletProvider>();
    final result = await provider.withdraw(amount, to);
    if (!mounted) return;
    // The balance changed: the wallet shows the new one.
    if (result.success) unawaited(provider.loadSummary());
    await showMovezoResultSheet(
      context,
      icon: result.success
          ? Icons.receipt_long_rounded
          : Icons.money_off_csred_rounded,
      iconColor: result.success ? colorsecondary : walletDebit,
      amount: '₹${formatRupees(amount)}',
      title: result.success
          ? 'wallet_payment_success'
          : 'wallet_payment_failed',
      // On failure, the server's reason (e.g. limit or KYC), so the driver
      // knows what to fix.
      message: result.success
          ? 'wallet_payment_success_body'
          : provider.actionError ?? 'wallet_payment_failed_body',
      // Success goes back to the wallet; a failure stays here to retry.
      buttonLabel: result.success ? 'wallet_back_to_wallet' : 'try_again',
      onButton: result.success ? () => Navigator.maybePop(context) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<WalletProvider>();
    final summary = provider.summary;
    final accounts = provider.payoutAccounts;
    Widget row(String label, String value, {bool strong = false}) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Expanded(
            child: AppLocalizedText(
              label.tr(),
              style: TextStyle(
                fontSize: Fonts.sizeRegular - 1,
                color: strong ? colorsecondary : colorregulartext,
              ),
            ),
          ),
          AppLocalizedText(
            value,
            translate: false,
            style: TextStyle(
              fontSize: strong ? 15 : Fonts.sizeRegular - 1,
              fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
              color: strong ? colorsecondary : colorregulartext,
            ),
          ),
        ],
      ),
    );
    return Scaffold(
      backgroundColor: colorbackground,
      appBar: const CommonAppBar(
        title: 'wallet_withdraw_title',
        subtitle: 'wallet_withdraw_subtitle',
      ),
      body: summary == null
          ? Center(
              // Loading, or it failed: say so and offer Retry.
              child: provider.isLoading
                  ? const CircularProgressIndicator()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppLocalizedText(
                          (provider.error ?? 'wallet_load_failed').tr(),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          key: const ValueKey('withdraw-retry'),
                          onPressed: provider.loadPayoutAccounts,
                          child: AppLocalizedText('retry'.tr()),
                        ),
                      ],
                    ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(25, 16, 25, 24),
              children: [
                WalletBalanceCard(balance: summary.availableBalance),
                const SizedBox(height: 12),
                WalletAmountField(
                  controller: _amount,
                  errorText: _errorText(summary),
                  onChanged: () => setState(() {}),
                  trailing: _amount.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () => setState(_amount.clear),
                          icon: Icon(
                            Icons.cancel_rounded,
                            color: themed(0xFFC9CDD6),
                            size: 18,
                          ),
                        ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final (i, preset)
                        in WithdrawMoneyScreen.presets.indexed) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: InkWell(
                          onTap: () => setState(() => _amount.text = '$preset'),
                          child: Container(
                            height: 22,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _value == preset
                                  ? themed(0xFFE3EAFE)
                                  : themed(0xFFF0F1F3),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: FittedBox(
                              child: AppLocalizedText(
                                '₹${formatRupees(preset)}',
                                translate: false,
                                style: TextStyle(
                                  fontSize: Fonts.sizeRegular - 1,
                                  fontWeight: _value == preset
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  color: _value == preset
                                      ? colorsecondary
                                      : colorRegularSubText,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                WalletInfoLine(
                  'wallet_withdraw_min_note'.tr(
                    args: [formatRupees(summary.minWithdrawal)],
                  ),
                  color: colorsecondary,
                ),
                // DA-07: withdrawing early is an advance on the daily
                // auto-payout, and it takes a business day.
                const SizedBox(height: 4),
                WalletInfoLine(
                  'wallet_withdraw_advance_note'.tr(),
                  key: const ValueKey('withdraw-advance-note'),
                  color: colorsecondary,
                ),
                const SizedBox(height: 4),
                WalletInfoLine(
                  'wallet_withdraw_processing'.tr(),
                  key: const ValueKey('withdraw-processing-note'),
                  color: colorsecondary,
                ),
                const SizedBox(height: 16),
                WalletSectionTitle(
                  'wallet_payout_accounts',
                  action: 'wallet_change',
                  onAction: _pickAccount,
                ),
                // The selected account only; Change picks another.
                WalletCard(
                  child: accounts.isEmpty && provider.error != null
                      // The accounts couldn't be loaded (not "none saved").
                      ? Row(
                          children: [
                            Expanded(
                              child: AppLocalizedText(provider.error!.tr()),
                            ),
                            TextButton(
                              onPressed: provider.loadPayoutAccounts,
                              child: AppLocalizedText('retry'.tr()),
                            ),
                          ],
                        )
                      : accounts.isEmpty
                      ? AppLocalizedText('wallet_no_payout_account'.tr())
                      : WalletOptionTile(
                          key: const ValueKey('withdraw-selected-account'),
                          icon: _iconOf(accounts[_selected(accounts)]),
                          title: accounts[_selected(accounts)].name,
                          subtitle: accounts[_selected(accounts)].masked,
                          onTap: _pickAccount,
                        ),
                ),
                const SizedBox(height: 12),
                WalletCard(
                  child: Column(
                    children: [
                      Row(
                        children: [
                          AppIcon(CommonImages.Document, color: colorsecondary),
                          const SizedBox(width: 6),
                          Expanded(
                            child: AppLocalizedText(
                              'wallet_withdrawal_details'.tr(),
                              style: TextStyle(
                                fontSize: Fonts.sizeRegular + 1,
                                fontWeight: FontWeight.w600,
                                color: colorregulartext,
                              ),
                            ),
                          ),
                        ],
                      ),
                      row('wallet_amount', '₹${formatRupees(_value)}'),
                      row('wallet_processing_fee', '₹0.00'),
                      const SizedBox(height: 8),
                      const WalletDashedDivider(),
                      row(
                        'wallet_you_will_receive',
                        '₹${formatRupees(_value)}',
                        strong: true,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                WalletNoteCard(
                  icon: Icons.error_outline_rounded,
                  iconColor: themed(0xFF1648FF),
                  iconBackground: colorSurface,
                  title: 'wallet_payout_next_day',
                  body: 'wallet_payout_next_day_body',
                ),
              ],
            ),
      bottomNavigationBar: summary == null
          ? null
          // No payout account yet: add one first (Profile → Bank Details).
          : accounts.isEmpty && provider.error != null
          ? null
          : accounts.isEmpty
          ? SafeArea(
              minimum: const EdgeInsets.fromLTRB(25, 8, 25, 12),
              child: MovezoPrimaryButton(
                key: const ValueKey('withdraw-add-account-button'),
                label: 'wallet_add_payout_account'.tr(),
                onPressed: () async {
                  if (JobLock.blocks(context)) return;
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const PayoutAccountScreen(),
                    ),
                  );
                  if (mounted) await provider.loadPayoutAccounts();
                },
              ),
            )
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(25, 8, 25, 12),
              child: MovezoPrimaryButton(
                label: 'wallet_continue'.tr(),
                loading: provider.isSubmitting,
                onPressed: provider.isSubmitting
                    ? null
                    : () => _continue(summary, accounts[_selected(accounts)]),
              ),
            ),
    );
  }
}
