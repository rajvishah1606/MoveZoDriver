import '../../../core/widgets/field_error_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../../core/widgets/movezo_result_sheet.dart';
import '../../../core/utils/phone_number_utils.dart';
import '../../profile/provider/profile_provider.dart';
import '../models/wallet_models.dart';
import '../provider/wallet_provider.dart';
import '../widgets/wallet_components.dart';

/// Loads dues on open; shared by the three dues screens.
mixin _LoadsDues<T extends StatefulWidget> on State<T> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<WalletProvider>().loadDues(),
    );
  }

  void open(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
}

Widget _settleNote() => WalletNoteCard(
  icon: Icons.warning_amber_rounded,
  iconColor: walletDebit,
  iconBackground: themed(0xFFFCE4E4),
  title: 'wallet_settle_title',
  body: 'wallet_settle_body',
);

Widget _limitLine(WalletSummary summary) => WalletInfoLine(
  'wallet_negative_limit'.tr(args: [formatRupees(summary.negativeLimit)]),
);

/// Why the driver owes money, and the shipments behind it.
class OutstandingDuesScreen extends StatefulWidget {
  const OutstandingDuesScreen({super.key});

  @override
  State<OutstandingDuesScreen> createState() => _OutstandingDuesScreenState();
}

class _OutstandingDuesScreenState extends State<OutstandingDuesScreen>
    with _LoadsDues {
  @override
  Widget build(BuildContext context) {
    final provider = context.watch<WalletProvider>();
    final summary = provider.summary;
    return Scaffold(
      backgroundColor: colorbackground,
      appBar: const CommonAppBar(
        title: 'wallet_outstanding_title',
        subtitle: 'wallet_outstanding_subtitle',
      ),
      body: summary == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(25, 16, 25, 24),
              children: [
                TotalOutstandingCard(amount: summary.outstanding),
                const SizedBox(height: 12),
                _limitLine(summary),
                const SizedBox(height: 16),
                const WalletSectionTitle('wallet_why_dues'),
                WalletCard(
                  child: Column(
                    children: [
                      _Reason(
                        icon: Icons.payments_outlined,
                        title: 'wallet_reason_cash',
                        body: 'wallet_reason_cash_body',
                      ),
                      Divider(height: 20, color: themed(0xFFEFEFEF)),
                      _Reason(
                        icon: Icons.percent_rounded,
                        title: 'wallet_reason_commission',
                        body: 'wallet_reason_commission_body',
                      ),
                    ],
                  ),
                ),
                for (final due in provider.dues.take(1)) ...[
                  const SizedBox(height: 12),
                  WalletCard(
                    child: Column(
                      children: [
                        WalletPartyHeader(
                          party: due.party,
                          trailing: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              AppLocalizedText(
                                due.party.orderId,
                                translate: false,
                                style: TextStyle(
                                  fontSize: Fonts.sizeRegular - 1,
                                  fontWeight: FontWeight.w700,
                                  color: colorregulartext,
                                ),
                              ),
                              const SizedBox(height: 4),
                              WalletPill(
                                'wallet_dues_pill',
                                color: walletDebit,
                              ),
                            ],
                          ),
                        ),
                        Divider(height: 18, color: themed(0xFFEFEFEF)),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: WalletRoute(party: due.party)),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                AppLocalizedText(
                                  due.commissionLabel,
                                  style: TextStyle(
                                    fontSize: Fonts.sizeRegular - 1,
                                    color: colorregulartext,
                                  ),
                                ),
                                AppLocalizedText(
                                  '-₹${formatRupees(summary.outstanding, decimals: true)}',
                                  translate: false,
                                  style: TextStyle(
                                    fontSize: Fonts.sizeRegular + 1,
                                    fontWeight: FontWeight.w700,
                                    color: walletDebit,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                _settleNote(),
              ],
            ),
      bottomNavigationBar: summary == null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(25, 8, 25, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  MovezoPrimaryButton(
                    label: 'wallet_pay_now'.tr(),
                    onPressed: summary.outstanding > 0
                        ? () => open(const PayOutstandingScreen())
                        : null,
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton(
                      onPressed: () => open(const DuesBreakdownScreen()),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: colorsecondary),
                        foregroundColor: colorregulartext,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                      child: AppLocalizedText(
                        'wallet_view_breakdown'.tr(),
                        style: const TextStyle(fontSize: Fonts.sizeBold),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _Reason extends StatelessWidget {
  const _Reason({required this.icon, required this.title, required this.body});
  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      WalletIconBadge(
        icon: icon,
        color: colorregulartext,
        background: themed(0xFFEDEFF5),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppLocalizedText(
              title.tr(),
              style: TextStyle(
                fontSize: Fonts.sizeRegular + 1,
                fontWeight: FontWeight.w600,
                color: colorregulartext,
              ),
            ),
            AppLocalizedText(
              body.tr(),
              style: TextStyle(fontSize: 7.5, color: colorRegularSubText),
            ),
          ],
        ),
      ),
    ],
  );
}

/// Shipment-wise list of what is owed.
class DuesBreakdownScreen extends StatefulWidget {
  const DuesBreakdownScreen({super.key});

  @override
  State<DuesBreakdownScreen> createState() => _DuesBreakdownScreenState();
}

class _DuesBreakdownScreenState extends State<DuesBreakdownScreen>
    with _LoadsDues {
  @override
  Widget build(BuildContext context) {
    final provider = context.watch<WalletProvider>();
    final summary = provider.summary;
    return Scaffold(
      backgroundColor: colorbackground,
      appBar: const CommonAppBar(
        title: 'wallet_breakdown_title',
        subtitle: 'wallet_breakdown_subtitle',
      ),
      body: summary == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(25, 16, 25, 24),
              children: [
                TotalOutstandingCard(amount: summary.outstanding),
                const SizedBox(height: 12),
                _limitLine(summary),
                const SizedBox(height: 16),
                const WalletSectionTitle('wallet_shipment_wise_dues'),
                for (final due in provider.dues) ...[
                  WalletCard(
                    child: Column(
                      children: [
                        WalletPartyHeader(
                          party: due.party,
                          trailing: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              AppLocalizedText(
                                due.fare == 0
                                    ? ''
                                    : '₹${formatRupees(due.fare)}',
                                translate: false,
                                style: TextStyle(
                                  fontSize: Fonts.sizeRegular - 1,
                                  fontWeight: FontWeight.w700,
                                  color: colorregulartext,
                                ),
                              ),
                              const SizedBox(height: 4),
                              WalletPill(
                                'wallet_dues_pill',
                                color: walletDebit,
                              ),
                            ],
                          ),
                        ),
                        if (due.party.from.isNotEmpty ||
                            due.party.to.isNotEmpty) ...[
                          Divider(height: 18, color: themed(0xFFEFEFEF)),
                          WalletRoute(party: due.party),
                        ],
                        Divider(height: 18, color: themed(0xFFEFEFEF)),
                        Row(
                          children: [
                            Expanded(
                              child: AppLocalizedText(
                                due.commissionLabel,
                                style: TextStyle(
                                  fontSize: Fonts.sizeRegular - 1,
                                  color: colorregulartext,
                                ),
                              ),
                            ),
                            AppLocalizedText(
                              '-₹${formatRupees(due.commission, decimals: true)}',
                              translate: false,
                              style: TextStyle(
                                fontSize: Fonts.sizeRegular - 1,
                                color: colorregulartext,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                _settleNote(),
              ],
            ),
      bottomNavigationBar: summary == null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(25, 8, 25, 12),
              child: MovezoPrimaryButton(
                label: 'wallet_pay_now'.tr(),
                onPressed: summary.outstanding > 0
                    ? () => open(const PayOutstandingScreen())
                    : null,
              ),
            ),
    );
  }
}

/// Pay all or part of the dues with UPI, card or net banking.
class PayOutstandingScreen extends StatefulWidget {
  const PayOutstandingScreen({super.key});

  /// Smallest partial payment, in rupees.
  static const minPayment = 10;

  @override
  State<PayOutstandingScreen> createState() => _PayOutstandingScreenState();
}

class _PayOutstandingScreenState extends State<PayOutstandingScreen>
    with _LoadsDues {
  final _amount = TextEditingController();
  // Not final, so the commented-out method picker can change it again.
  // ignore: prefer_final_fields
  PaymentMethodKind _method = PaymentMethodKind.upi;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  // Only the commented-out part-payment used this.
  // /// Error key for the typed amount, or null when payable.
  // String? _amountError(num outstanding) {
  // final value = num.tryParse(_amount.text.trim());
  // if (value == null) return 'wallet_enter_amount';
  // if (value < PayOutstandingScreen.minPayment) return 'wallet_pay_min';
  // if (value > outstanding) return 'wallet_pay_max';
  // return null;
  // }

  /// Pays the full current dues: the server sets the amount and Razorpay
  /// Checkout offers UPI, card and net banking.
  Future<void> _pay(WalletSummary summary) async {
    // A typed part-payment isn't possible with the wallet API (the server
    // calculates the amount):
    // final error = _amountError(summary.outstanding);
    // if (error != null) {
    // ScaffoldMessenger.of(context).showSnackBar(
    // SnackBar(
    // content: AppLocalizedText(
    // error.tr(
    // args: [
    // '${PayOutstandingScreen.minPayment}',
    // formatRupees(summary.outstanding, decimals: true),
    // ],
    // ),
    // ),
    // backgroundColor: Colors.red.shade700,
    // behavior: SnackBarBehavior.floating,
    // ),
    // );
    // return;
    // }
    // final amount = num.parse(_amount.text.trim());
    final provider = context.read<WalletProvider>();
    // The driver's own number and email go into Checkout, so it never asks
    // for one.
    final profile = context.read<ProfileProvider?>();
    final phone = PhoneNumberUtils.localDigits(profile?.phone ?? '');
    final result = await provider.payDues(
      summary.outstanding,
      _method,
      contact: phone.length == 10 ? '+91$phone' : null,
      email: (profile?.email ?? '').isEmpty ? null : profile!.email,
    );
    // Always re-read the ledger after Checkout returns (success, cancel,
    // failure, or pending). The wallet API is authoritative for the next UI.
    await provider.loadSummary();
    if (!mounted) return;
    final amount = result.success ? result.amount : summary.outstanding;
    // Closing Checkout isn't a failed payment.
    if (!result.success && provider.actionError == 'wallet_payment_cancelled') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: AppLocalizedText('wallet_payment_cancelled'.tr()),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    // Taken by Razorpay but not yet confirmed: not shown as paid.
    if (result.pending) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: AppLocalizedText('wallet_payment_processing'.tr()),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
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
      // On failure, the server's or Razorpay's reason when there is one.
      message: result.success
          ? 'wallet_payment_success_body'
          : provider.actionError ?? 'wallet_payment_failed_body',
      buttonLabel: 'wallet_back_to_wallet',
      onButton: () => Navigator.popUntil(
        context,
        (route) => route.settings.name != null || route.isFirst,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<WalletProvider>();
    final summary = provider.summary;
    // Only the commented-out method picker used this.
    // final methods = <(PaymentMethodKind, IconData, String, String?)>[
    // (
    // PaymentMethodKind.upi,
    // Icons.account_balance_wallet_rounded,
    // 'wallet_method_upi',
    // null,
    // ),
    // (
    // PaymentMethodKind.card,
    // Icons.credit_card_rounded,
    // 'wallet_method_card',
    // 'wallet_method_card_sub',
    // ),
    // (
    // PaymentMethodKind.netBanking,
    // Icons.account_balance_rounded,
    // 'wallet_method_netbanking',
    // null,
    // ),
    // ];
    return Scaffold(
      backgroundColor: colorbackground,
      appBar: const CommonAppBar(
        title: 'wallet_pay_title',
        subtitle: 'wallet_pay_subtitle',
      ),
      body: summary == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(25, 16, 25, 24),
              children: [
                TotalOutstandingCard(amount: summary.outstanding),
                const SizedBox(height: 16),
                const WalletSectionTitle('wallet_amount_to_pay'),
                // The server sets the amount (full current dues); the
                // method is picked in Razorpay Checkout.
                WalletCard(
                  child: Row(
                    children: [
                      Expanded(
                        child: AppLocalizedText(
                          'wallet_pay_full_dues'.tr(),
                          style: TextStyle(
                            fontSize: Fonts.sizeRegular,
                            color: colorRegularSubText,
                          ),
                        ),
                      ),
                      AppLocalizedText(
                        '₹${formatRupees(summary.outstanding, decimals: true)}',
                        translate: false,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: colorregulartext,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                AppLocalizedText(
                  'wallet_pay_method_in_checkout'.tr(),
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular - 1,
                    color: colorRegularSubText,
                  ),
                ),

                // Part-payment and in-app method choice, not supported by the
                // wallet API (server-set amount, Razorpay Checkout):
                // WalletAmountField(
                // controller: _amount,
                // onChanged: () => setState(() {}),
                // trailing: TextButton(
                // onPressed: () => setState(
                // () => _amount.text = formatRupees(
                // summary.outstanding,
                // ).replaceAll(',', ''),
                // ),
                // style: TextButton.styleFrom(
                // backgroundColor: themed(0xFFE3EAFE),
                // minimumSize: const Size(0, 28),
                // padding: const EdgeInsets.symmetric(horizontal: 10),
                // ),
                // child: AppLocalizedText(
                // 'wallet_pay_full'.tr(),
                // style: TextStyle(
                // fontSize: Fonts.sizeRegular - 1,
                // fontWeight: FontWeight.w700,
                // color: colorsecondary,
                // ),
                // ),
                // ),
                // ),
                // const SizedBox(height: 5),
                // AppLocalizedText(
                // 'wallet_pay_partial_hint'.tr(
                // args: ['${PayOutstandingScreen.minPayment}'],
                // ),
                // style: TextStyle(
                // fontSize: Fonts.sizeRegular - 1.5,
                // color: colorRegularSubText,
                // ),
                // ),
                // const SizedBox(height: 16),
                // const WalletSectionTitle('wallet_payment_method'),
                // WalletCard(
                // child: Column(
                // children: [
                // for (final (i, m) in methods.indexed) ...[
                // if (i > 0) const SizedBox(height: 8),
                // WalletOptionTile(
                // icon: m.$2,
                // title: m.$3,
                // subtitle: m.$4,
                // selected: _method == m.$1,
                // onTap: () => setState(() => _method = m.$1),
                // ),
                // ],
                // ],
                // ),
                // ),
              ],
            ),
      bottomNavigationBar: summary == null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(25, 8, 25, 12),
              child: MovezoPrimaryButton(
                label: 'wallet_pay_now'.tr(),
                loading: provider.isSubmitting,
                onPressed: provider.isSubmitting || summary.outstanding <= 0
                    ? null
                    : () => _pay(summary),
              ),
            ),
    );
  }
}

/// "₹ | amount" input from the designs; also used to withdraw.
class WalletAmountField extends StatelessWidget {
  const WalletAmountField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.trailing,
    this.errorText,
  });
  final String? errorText;
  final TextEditingController controller;
  final VoidCallback onChanged;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: errorText == null ? themed(0xFFB7CCFB) : error,
        ),
      ),
      child: Row(
        children: [
          AppLocalizedText(
            '₹',
            translate: false,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: colorsecondary,
            ),
          ),
          Container(
            width: 1,
            height: 22,
            margin: const EdgeInsets.symmetric(horizontal: 9),
            color: themed(0xFFDADADA),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: (_) => onChanged(),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(
                  RegExp(r'^\d{0,7}(\.\d{0,2})?'),
                ),
              ],
              style: TextStyle(fontSize: 18, color: colorregulartext),
              // Plain field: the outer box is the border (the app theme
              // would add its own).
              decoration: InputDecoration(
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                contentPadding: EdgeInsets.zero,
                isDense: true,
                hintText: '250',
                hintStyle: TextStyle(fontSize: 18, color: themed(0xFFB8BFCF)),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [box, if (errorText != null) FieldErrorText(errorText!)],
    );
  }
}
