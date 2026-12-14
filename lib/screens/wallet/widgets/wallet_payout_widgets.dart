import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../provider/wallet_provider.dart';
import 'wallet_components.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';

/// Asks what's wrong and sends it to POST /payouts/me/wallet/issues.
Future<void> showReportIssueSheet(
  BuildContext context, {
  String? transactionId,
  String? settlementId,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: colorSurface,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
  ),
  builder: (_) => _ReportIssueSheet(
    transactionId: transactionId,
    settlementId: settlementId,
  ),
);

class _ReportIssueSheet extends StatefulWidget {
  const _ReportIssueSheet({this.transactionId, this.settlementId});
  final String? transactionId;
  final String? settlementId;

  @override
  State<_ReportIssueSheet> createState() => _ReportIssueSheetState();
}

class _ReportIssueSheetState extends State<_ReportIssueSheet> {
  final _message = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final message = _message.text.trim();
    if (message.length < 10) {
      setState(() => _error = 'wallet_issue_too_short');
      return;
    }
    final provider = context.read<WalletProvider>();
    final sent = await provider.reportIssue(
      message: message,
      transactionId: widget.transactionId,
      settlementId: widget.settlementId,
    );
    if (!mounted) return;
    if (!sent) {
      setState(() => _error = provider.actionError ?? 'wallet_issue_failed');
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(
        content: AppLocalizedText('wallet_issue_sent'.tr()),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sending = context.watch<WalletProvider>().isSubmitting;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppLocalizedText(
            'wallet_report_issue'.tr(),
            style: TextStyle(
              fontSize: Fonts.sizeTitle,
              fontWeight: FontWeight.w700,
              color: colorregulartext,
            ),
          ),
          const SizedBox(height: 4),
          AppLocalizedText(
            'wallet_report_issue_desc'.tr(),
            style: TextStyle(
              fontSize: Fonts.sizeRegular,
              color: colorRegularSubText,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('wallet-issue-message'),
            controller: _message,
            maxLines: 4,
            maxLength: 300,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            style: TextStyle(fontSize: Fonts.sizeBold, color: colorregulartext),
            decoration: InputDecoration(
              hintText: 'wallet_report_issue_hint'.tr(),
              errorText: _error?.tr(),
            ),
          ),
          const SizedBox(height: 8),
          MovezoPrimaryButton(
            label: 'wallet_report_issue_send'.tr(),
            loading: sending,
            onPressed: sending ? null : _send,
          ),
        ],
      ),
    );
  }
}

/// Payouts to the driver's bank (GET /payouts/me/wallet/settlements).
class SettlementsScreen extends StatefulWidget {
  const SettlementsScreen({super.key});

  @override
  State<SettlementsScreen> createState() => _SettlementsScreenState();
}

class _SettlementsScreenState extends State<SettlementsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<WalletProvider>().loadSettlements(),
    );
  }

  static Color _statusColor(String status) => switch (status) {
    'paid' => walletCredit,
    'failed' || 'reversed' => walletDebit,
    'on_hold' => Colors.orange.shade800,
    _ => colorsecondary,
  };

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<WalletProvider>();
    final settlements = provider.settlements;
    return Scaffold(
      backgroundColor: colorbackground,
      appBar: const CommonAppBar(
        title: 'wallet_payout_history',
        subtitle: 'wallet_payout_history_subtitle',
      ),
      body: RefreshIndicator(
        onRefresh: provider.loadSettlements,
        child: provider.isLoading && settlements.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : settlements.isEmpty
            ? ListView(
                children: [
                  const SizedBox(height: 120),
                  AppIcon(
                    CommonImages.bank_Details,
                    size: 40,
                    color: colorDarkGrey,
                  ),
                  const SizedBox(height: 8),
                  AppLocalizedText(
                    (provider.error ?? 'wallet_no_payouts').tr(),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: Fonts.sizeBold,
                      color: colorRegularSubText,
                    ),
                  ),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(25, 12, 25, 32),
                itemCount: settlements.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final s = settlements[index];
                  return WalletCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: AppLocalizedText(
                                '₹${formatRupees(s.amount, decimals: true)}',
                                translate: false,
                                style: TextStyle(
                                  fontSize: Fonts.sizeTitle,
                                  fontWeight: FontWeight.w700,
                                  color: colorregulartext,
                                ),
                              ),
                            ),
                            WalletPill(
                              'wallet_payout_status_${s.status.isEmpty ? 'scheduled' : s.status}',
                              color: _statusColor(s.status),
                            ),
                          ],
                        ),
                        if (s.at != null) ...[
                          const SizedBox(height: 4),
                          AppLocalizedText(
                            transactionDate(s.at!),
                            translate: false,
                            style: TextStyle(
                              fontSize: Fonts.sizeRegular,
                              color: colorRegularSubText,
                            ),
                          ),
                        ],
                        if (s.utr != null) ...[
                          const SizedBox(height: 4),
                          AppLocalizedText(
                            'wallet_payout_utr'.tr(args: [s.utr!]),
                            style: TextStyle(
                              fontSize: Fonts.sizeRegular,
                              color: colorregulartext,
                            ),
                          ),
                        ],
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () => showReportIssueSheet(
                              context,
                              settlementId: s.id,
                            ),
                            child: AppLocalizedText(
                              'wallet_report_issue'.tr(),
                              style: TextStyle(
                                fontSize: Fonts.sizeRegular,
                                fontWeight: FontWeight.w600,
                                color: colorsecondary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}
