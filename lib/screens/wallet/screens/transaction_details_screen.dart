import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../models/wallet_models.dart';
import '../widgets/wallet_components.dart';
import '../widgets/wallet_payout_widgets.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';

/// "razorpayPaymentId" → "Razorpay Payment Id".
String _referenceLabel(String key) => key
    .replaceAllMapped(RegExp('([a-z])([A-Z])'), (m) => '${m[1]} ${m[2]}')
    .replaceAll('_', ' ')
    .split(' ')
    .where((word) => word.isNotEmpty)
    .map((word) => word[0].toUpperCase() + word.substring(1))
    .join(' ');

class TransactionDetailsScreen extends StatelessWidget {
  const TransactionDetailsScreen({
    super.key,
    required this.transaction,
    this.onContactSupport,
  });
  final WalletTransaction transaction;
  final VoidCallback? onContactSupport;

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    final (icon, color, background) = transactionStyle(t.type);
    final party = t.counterparty;
    final status = transactionStatus(t);
    final duesLine = transactionDuesLine(t);
    Widget infoRow(String label, String value) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Expanded(
            child: AppLocalizedText(
              label.tr(),
              style: TextStyle(
                fontSize: Fonts.sizeRegular - 1,
                color: colorregulartext,
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Long server ids wrap instead of running off the card.
          Expanded(
            flex: 2,
            child: AppLocalizedText(
              value,
              translate: false,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: Fonts.sizeRegular - 1,
                color: colorregulartext,
              ),
            ),
          ),
        ],
      ),
    );
    return Scaffold(
      backgroundColor: colorbackground,
      appBar: const CommonAppBar(
        title: 'wallet_details_title',
        subtitle: 'wallet_details_subtitle',
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(25, 16, 25, 32),
        children: [
          WalletCard(
            color: background.withValues(alpha: 0.6),
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                WalletIconBadge(
                  icon: icon,
                  color: color,
                  background: background,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppLocalizedText(
                        transactionTitle(t),
                        style: TextStyle(
                          fontSize: Fonts.sizeRegular + 0.5,
                          fontWeight: FontWeight.w600,
                          color: colorregulartext,
                        ),
                      ),
                      AppLocalizedText(
                        transactionSubtitle(t),
                        translate: false,
                        style: TextStyle(
                          fontSize: 9.5,
                          color: colorRegularSubText,
                        ),
                      ),
                      AppLocalizedText(
                        transactionDate(t.at),
                        translate: false,
                        style: TextStyle(
                          fontSize: 7.5,
                          color: colorRegularSubText,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    AppLocalizedText(
                      signedAmount(t),
                      translate: false,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: t.isCredit ? walletCredit : walletDebit,
                      ),
                    ),
                    const SizedBox(height: 4),
                    WalletPill(
                      status?.$1 ?? 'wallet_status_${t.status.toLowerCase()}',
                      color: status?.$2 ?? walletCredit,
                    ),
                  ],
                ),
              ],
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
                    AppLocalizedText(
                      'wallet_transaction_information'.tr(),
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular + 1,
                        fontWeight: FontWeight.w600,
                        color: colorregulartext,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                infoRow('wallet_transaction_id', t.id),
                if (t.shipmentId != null)
                  infoRow('wallet_shipment_id', t.shipmentId!),
                if (duesLine != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: AppLocalizedText(
                        duesLine,
                        translate: false,
                        style: TextStyle(
                          fontSize: Fonts.sizeRegular - 1,
                          fontWeight: FontWeight.w600,
                          color: colorregulartext,
                        ),
                      ),
                    ),
                  ),
                // Payment, order and payout references from the server.
                for (final MapEntry(:key, :value) in t.references.entries)
                  infoRow(_referenceLabel(key), value),
              ],
            ),
          ),
          if (party != null) ...[
            const SizedBox(height: 12),
            WalletCard(
              child: Column(
                children: [
                  WalletPartyHeader(
                    party: party,
                    showRole: true,
                    showOrder: false,
                    trailing: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        AppLocalizedText(
                          party.orderId,
                          translate: false,
                          style: TextStyle(
                            fontSize: Fonts.sizeRegular - 1,
                            fontWeight: FontWeight.w700,
                            color: colorregulartext,
                          ),
                        ),
                        const SizedBox(height: 4),
                        WalletPill(
                          'wallet_status_${party.status.toLowerCase()}',
                          color: walletCredit,
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 18, color: themed(0xFFEFEFEF)),
                  WalletRoute(party: party),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          WalletNoteCard(
            icon: Icons.error_outline_rounded,
            iconColor: colorsecondary,
            iconBackground: themed(0xFFE6ECFE),
            title: 'wallet_need_help',
            body: 'wallet_need_help_body',
            // Reports the transaction (POST /payouts/me/wallet/issues).
            trailing: FilledButton(
              key: const ValueKey('wallet-report-issue'),
              onPressed:
                  onContactSupport ??
                  () => showReportIssueSheet(context, transactionId: t.id),
              style: FilledButton.styleFrom(
                backgroundColor: colorsecondary,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 30),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
              child: AppLocalizedText(
                'wallet_report_issue'.tr(),
                style: const TextStyle(
                  fontSize: Fonts.sizeRegular,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
