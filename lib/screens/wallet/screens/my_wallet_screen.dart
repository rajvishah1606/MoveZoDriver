import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../provider/wallet_provider.dart';
import '../widgets/wallet_payout_widgets.dart';
import '../widgets/wallet_components.dart';
import 'outstanding_dues_screen.dart';
import 'transaction_details_screen.dart';
import 'transactions_screen.dart';
// import 'withdraw_money_screen.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';
import '../../referral/screens/refer_earn_screen.dart';

class MyWalletScreen extends StatefulWidget {
  const MyWalletScreen({super.key, this.showBackButton = true});

  /// Off as the bottom-bar Wallet tab (there is nothing to go back to).
  final bool showBackButton;

  @override
  State<MyWalletScreen> createState() => _MyWalletScreenState();
}

class _MyWalletScreenState extends State<MyWalletScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<WalletProvider>().loadSummary(),
    );
  }

  void _open(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<WalletProvider>();
    final summary = provider.summary;
    return Scaffold(
      backgroundColor: colorbackground,
      appBar: CommonAppBar(
        title: 'wallet_title',
        subtitle: 'wallet_subtitle',
        showBackButton: widget.showBackButton,
      ),
      body: summary == null
          ? Center(
              child: provider.isLoading
                  ? const CircularProgressIndicator()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppLocalizedText('wallet_load_failed'.tr()),
                        TextButton(
                          onPressed: provider.loadSummary,
                          child: AppLocalizedText('retry'.tr()),
                        ),
                      ],
                    ),
            )
          : RefreshIndicator(
              onRefresh: provider.loadSummary,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(25, 16, 25, 16),
                children: [
                  // Dues reached the limit: no going online until paid.
                  if (summary.isFrozen) ...[
                    WalletCard(
                      color: themed(0xFFFDF1F1),
                      borderColor: themed(0xFFF6C8C8),
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.lock_rounded,
                            color: walletDebit,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppLocalizedText(
                                  'account_frozen_title'.tr(),
                                  translate: false,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: walletDebit,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                AppLocalizedText(
                                  'account_frozen_pay_first'.tr(),
                                  translate: false,
                                  style: TextStyle(
                                    fontSize: Fonts.sizeRegular,
                                    color: colorregulartext,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                GestureDetector(
                                  onTap: () =>
                                      _open(const OutstandingDuesScreen()),
                                  child: AppLocalizedText(
                                    'wallet_pay_now'.tr(),
                                    translate: false,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: walletDebit,
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  WalletBalanceCard(
                    balance: summary.netBalance,
                    actions: Row(
                      children: [
                        // Withdraw is hidden for now.
                        // Expanded(
                        //   child: _BalanceButton(
                        //     key: const ValueKey('wallet-withdraw'),
                        //     icon: Icons.file_upload_outlined,
                        //     label: 'wallet_withdraw_money',
                        //     filled: true,
                        //     onTap: () => _open(const WithdrawMoneyScreen()),
                        //   ),
                        // ),
                        // const SizedBox(width: 10),
                        Expanded(
                          child: _BalanceButton(
                            label: 'wallet_trans_history',
                            trailing: Icons.chevron_right_rounded,
                            onTap: () => _open(const TransactionsScreen()),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Points and referrals aren't in the wallet API yet.
                  if (summary.points > 0 || summary.referralEarnings > 0) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _StatTile(
                            icon: Icons.toll_rounded,
                            iconColor: themed(0xFFF2A516),
                            background: themed(0xFFFFF8E6),
                            border: themed(0xFFFBE2A6),
                            label: 'wallet_movezo_points',
                            value: '${formatRupees(summary.points)} pts',
                            note: '= ₹${formatRupees(summary.pointsValue)}',
                            onTap: () =>
                                _open(const TransactionsScreen(initialTab: 3)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _StatTile(
                            icon: Icons.groups_rounded,
                            iconColor: walletCredit,
                            background: themed(0xFFEFFBF3),
                            border: themed(0xFFBDE8CC),
                            label: 'wallet_referral_earnings',
                            value:
                                '₹${formatRupees(summary.referralEarnings, decimals: true)}',
                            note: 'wallet_from_referrals'.tr(),
                            onTap: () =>
                                _open(const TransactionsScreen(initialTab: 2)),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (summary.outstanding > 0) ...[
                    const SizedBox(height: 10),
                    _StatTile(
                      icon: Icons.remove_circle_rounded,
                      iconColor: walletDebit,
                      background: themed(0xFFFDF1F1),
                      border: themed(0xFFF6C8C8),
                      label: 'wallet_outstanding_dues',
                      value:
                          '-₹${formatRupees(summary.outstanding, decimals: true)}',
                      valueColor: walletDebit,
                      // The wallet API has no due limit yet.
                      valueSuffix: summary.negativeLimit <= 0
                          ? null
                          : 'wallet_max_limit'.tr(
                              args: [formatRupees(summary.negativeLimit)],
                            ),
                      note: 'wallet_cash_collected'.tr(),
                      onTap: () => _open(const OutstandingDuesScreen()),
                    ),
                  ],
                  if (summary.freeShipmentsLeft > 0) ...[
                    const SizedBox(height: 10),
                    WalletCard(
                      color: themed(0xFFEFF4FF),
                      borderColor: themed(0xFFB7CCFB),
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          WalletIconBadge(
                            icon: Icons.card_giftcard_rounded,
                            color: colorsecondary,
                            background: themed(0xFFDDE7FE),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppLocalizedText(
                                  'wallet_free_shipments_title'.tr(
                                    args: ['${summary.freeShipmentsLeft}'],
                                  ),
                                  style: TextStyle(
                                    fontSize: Fonts.sizeBold,
                                    fontWeight: FontWeight.w600,
                                    color: colorregulartext,
                                  ),
                                ),
                                AppLocalizedText(
                                  'wallet_free_shipments_body'.tr(
                                    args: ['${summary.freeShipmentsLeft}'],
                                  ),
                                  style: TextStyle(
                                    fontSize: Fonts.sizeCaption,
                                    color: colorRegularSubText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          AppIcon(
                            CommonImages.Arrow_right,
                            color: colorsecondary,
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  WalletCard(
                    padding: EdgeInsets.zero,
                    child: Material(
                      type: MaterialType.transparency,
                      child: ListTile(
                        key: const ValueKey('wallet-payout-history'),
                        dense: true,
                        leading: AppIcon(
                          CommonImages.bank_Details,
                          color: colorsecondary,
                        ),
                        title: AppLocalizedText(
                          'wallet_payout_history'.tr(),
                          style: TextStyle(
                            fontSize: Fonts.sizeBold,
                            fontWeight: FontWeight.w600,
                            color: colorregulartext,
                          ),
                        ),
                        trailing: AppIcon(
                          CommonImages.Arrow_right,
                          color: colorsecondary,
                        ),
                        onTap: () => _open(const SettlementsScreen()),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  WalletSectionTitle(
                    'wallet_recent_transactions',
                    action: 'wallet_view_all',
                    onAction: () => _open(const TransactionsScreen()),
                  ),
                  WalletCard(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Column(
                      children: [
                        if (summary.recent.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 18),
                            child: AppLocalizedText(
                              'wallet_no_transactions'.tr(),
                              style: TextStyle(
                                fontSize: Fonts.sizeRegular,
                                color: colorRegularSubText,
                              ),
                            ),
                          ),
                        for (final (i, t) in summary.recent.indexed) ...[
                          if (i > 0)
                            Divider(height: 1, color: themed(0xFFEFEFEF)),
                          TransactionTile(
                            transaction: t,
                            onTap: () =>
                                _open(TransactionDetailsScreen(transaction: t)),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
      // Refer & Earn stays pinned while the wallet scrolls.
      bottomNavigationBar: summary == null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(25, 8, 25, 12),
              child: GestureDetector(
                key: const ValueKey('wallet-refer-earn'),
                behavior: HitTestBehavior.opaque,
                onTap: () => _open(const ReferEarnScreen()),
                child: WalletNoteCard(
                  icon: Icons.person_add_alt_1_rounded,
                  iconColor: walletCredit,
                  iconBackground: themed(0xFFDDF7E7),
                  title: 'wallet_refer_earn',
                  body: 'wallet_invite_drivers',
                  trailing: AppIcon(
                    CommonImages.Arrow_right,
                    color: colorsecondary,
                  ),
                ),
              ),
            ),
    );
  }
}

class _BalanceButton extends StatelessWidget {
  // The unused options are the hidden Withdraw button's.
  const _BalanceButton({
    // ignore: unused_element_parameter
    super.key,
    required this.label,
    required this.onTap,
    // ignore: unused_element_parameter
    this.icon,
    this.trailing,
    // ignore: unused_element_parameter
    this.filled = false,
  });
  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final IconData? trailing;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final color = filled ? colorsecondary : Colors.white;
    return Material(
      color: filled ? colorSurface : Colors.white.withValues(alpha: 0.18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(5),
        side: filled
            ? BorderSide.none
            : const BorderSide(color: Colors.white70),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(5),
        child: SizedBox(
          height: 30,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: color),
                const SizedBox(width: 5),
              ],
              Flexible(
                child: AppLocalizedText(
                  label.tr(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
              if (trailing != null) Icon(trailing, size: 16, color: color),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.iconColor,
    required this.background,
    required this.border,
    required this.label,
    required this.value,
    required this.note,
    this.valueColor,
    this.valueSuffix,
    this.onTap,
  });
  final IconData icon;
  final Color iconColor;
  final Color background;
  final Color border;
  final String label;
  final String value;
  final String note;
  final Color? valueColor;
  final String? valueSuffix;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(10),
    child: WalletCard(
      color: background,
      borderColor: border,
      padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
      child: Row(
        children: [
          WalletIconBadge(
            icon: icon,
            color: iconColor,
            background: iconColor.withValues(alpha: 0.15),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLocalizedText(
                  label.tr(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: Fonts.sizeCaption,
                    fontWeight: FontWeight.w500,
                    color: colorregulartext,
                  ),
                ),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: value,
                        style: TextStyle(
                          fontSize: Fonts.sizeBold,
                          fontWeight: FontWeight.w700,
                          color: valueColor ?? colorregulartext,
                        ),
                      ),
                      if (valueSuffix != null)
                        TextSpan(
                          text: '  $valueSuffix',
                          style: TextStyle(
                            fontSize: Fonts.sizeCaption,
                            color: colorregulartext,
                          ),
                        ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                AppLocalizedText(
                  note,
                  translate: false,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: Fonts.sizeCaption,
                    color: colorRegularSubText,
                  ),
                ),
              ],
            ),
          ),
          AppIcon(CommonImages.Arrow_right, size: 18, color: iconColor),
        ],
      ),
    ),
  );
}
