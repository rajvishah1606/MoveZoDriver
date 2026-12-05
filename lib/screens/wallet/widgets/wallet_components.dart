import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' as intl;

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../models/wallet_models.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';

// Sizes follow the Figma frames (402pt wide). Text parameters named
// title/body/label/message/text are translation keys, translated here.
final walletCredit = themed(0xFF16A34A);
final walletDebit = themed(0xFFE5252A);
final walletDuesBackground = themed(0xFFFCEEEE);

/// Indian grouping: 1420 -> "1,420", 80 with [decimals] -> "80.00".
String formatRupees(num value, {bool decimals = false}) => intl.NumberFormat(
  decimals || value % 1 != 0 ? '#,##,##0.00' : '#,##,##0',
  'en_IN',
).format(value);

/// "₹880", or "-₹1.63" when money is owed.
String signedRupees(num value) =>
    '${value < 0 ? '-' : ''}₹${formatRupees(value.abs())}';

/// "+ ₹880", "- ₹500", or "+ 50" for points.
String signedAmount(WalletTransaction t) =>
    '${t.isCredit ? '+' : '-'} ${t.isPoints ? '' : '₹'}'
    '${formatRupees(t.amount.abs())}';

String transactionDate(DateTime at) =>
    intl.DateFormat('d MMM yyyy, hh:mm a').format(at);

/// Translation key of each type's title.
String transactionTitleKey(WalletTransactionType type) => switch (type) {
  WalletTransactionType.referral => 'wallet_type_referral',
  WalletTransactionType.shipment => 'wallet_type_shipment',
  WalletTransactionType.cashCollection => 'wallet_type_cash_collection',
  WalletTransactionType.points => 'wallet_type_points',
  WalletTransactionType.withdrawal => 'wallet_type_withdrawal',
  WalletTransactionType.dues => 'wallet_type_dues',
};

/// The row's title: "Trip Earnings", "Withdrawal Request"…
String transactionTitle(WalletTransaction t) => switch (t.kind) {
  null => transactionTitleKey(t.type),
  WalletEntryKind.cashTrip ||
  WalletEntryKind.digitalTrip => 'wallet_title_trip_earnings',
  WalletEntryKind.withdrawalRequest => 'wallet_title_withdrawal_request',
  WalletEntryKind.withdrawalPaid => 'wallet_title_withdrawal_success',
  WalletEntryKind.withdrawalFailed => 'wallet_title_withdrawal_failed',
  WalletEntryKind.duesPayment => 'wallet_title_dues_payment',
  WalletEntryKind.duesAdjustment => 'wallet_title_dues_adjustment',
}.tr();

/// "Cash Collection · Trip #25".
String transactionSubtitle(WalletTransaction t) {
  final kind = t.kind;
  if (kind == null) return t.subtitle;
  final (method, referenceKey) = switch (kind) {
    WalletEntryKind.cashTrip => (
      'wallet_via_cash_collection',
      'wallet_ref_trip',
    ),
    WalletEntryKind.digitalTrip => ('wallet_via_qr_payment', 'wallet_ref_trip'),
    WalletEntryKind.withdrawalRequest || WalletEntryKind.withdrawalFailed => (
      'wallet_via_bank_withdrawal',
      'wallet_ref_request',
    ),
    WalletEntryKind.withdrawalPaid => (
      'wallet_via_bank_transfer',
      'wallet_ref_request',
    ),
    WalletEntryKind.duesPayment => (
      t.paidByUpi ? 'wallet_via_upi_payment' : 'wallet_via_online_payment',
      'wallet_ref_transaction',
    ),
    WalletEntryKind.duesAdjustment => (
      'wallet_via_dues_set_off',
      'wallet_ref_transaction',
    ),
  };
  final reference = t.reference;
  return [
    method.tr(),
    if (reference != null) referenceKey.tr(args: [reference]),
  ].join(' · ');
}

/// The word under the amount and its colour; null for other entries.
(String, Color)? transactionStatus(WalletTransaction t) => switch (t.kind) {
  null => null,
  WalletEntryKind.cashTrip when t.amount < 0 => (
    'wallet_status_due_added',
    walletDebit,
  ),
  WalletEntryKind.cashTrip ||
  WalletEntryKind.digitalTrip ||
  WalletEntryKind.duesPayment => ('wallet_status_credited', walletCredit),
  WalletEntryKind.duesAdjustment => (
    'wallet_status_adjusted',
    themed(0xFFD98200),
  ),
  WalletEntryKind.withdrawalRequest => (
    'wallet_status_pending',
    themed(0xFFD98200),
  ),
  WalletEntryKind.withdrawalPaid => ('wallet_status_completed', walletCredit),
  WalletEntryKind.withdrawalFailed => ('wallet_status_failed', walletDebit),
};

/// The dues change shown beside a balance change, e.g. "Platform due
/// +₹6.26"; null when there is none or the amount already shows it.
String? transactionDuesLine(WalletTransaction t) {
  final due = t.platformDueDelta;
  if (t.kind == null ||
      t.kind == WalletEntryKind.duesPayment ||
      t.amountIsDue ||
      due == 0) {
    return null;
  }
  return (due > 0 ? 'wallet_due_added_line' : 'wallet_due_paid_line').tr(
    args: [formatRupees(due.abs())],
  );
}

/// Icon and colours for each transaction type.
(IconData, Color, Color) transactionStyle(WalletTransactionType type) =>
    switch (type) {
      WalletTransactionType.referral => (
        Icons.groups_rounded,
        themed(0xFF16A34A),
        themed(0xFFDDF7E7),
      ),
      WalletTransactionType.shipment => (
        Icons.local_shipping_rounded,
        themed(0xFF3B6FF5),
        themed(0xFFE1E9FD),
      ),
      WalletTransactionType.cashCollection => (
        Icons.payments_outlined,
        walletDebit,
        themed(0xFFFCE4E4),
      ),
      WalletTransactionType.points => (
        Icons.toll_rounded,
        themed(0xFFF2A516),
        themed(0xFFFFF0D2),
      ),
      WalletTransactionType.withdrawal => (
        Icons.account_balance_rounded,
        walletDebit,
        themed(0xFFFCE4E4),
      ),
      WalletTransactionType.dues => (
        Icons.percent_rounded,
        walletDebit,
        themed(0xFFFCE4E4),
      ),
    };

class WalletIconBadge extends StatelessWidget {
  const WalletIconBadge({
    super.key,
    required this.icon,
    required this.color,
    required this.background,
    this.size = 32,
  });
  final IconData icon;
  final Color color;
  final Color background;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: background, shape: BoxShape.circle),
    child: Icon(icon, color: color, size: size * 0.55),
  );
}

/// White rounded section, as in the designs.
class WalletCard extends StatelessWidget {
  const WalletCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.color,
    this.borderColor,
  });
  final Widget child;
  final EdgeInsets padding;

  /// Defaults to the card surface.
  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: color ?? colorSurface,
      borderRadius: BorderRadius.circular(10),
      border: borderColor == null ? null : Border.all(color: borderColor!),
    ),
    child: child,
  );
}

class WalletSectionTitle extends StatelessWidget {
  const WalletSectionTitle(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: AppLocalizedText(
            title.tr(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: Fonts.sizeRegular + 1,
              fontWeight: FontWeight.w700,
              color: colorregulartext,
            ),
          ),
        ),
        if (action != null)
          InkWell(
            onTap: onAction,
            child: AppLocalizedText(
              action!.tr(),
              style: TextStyle(
                fontSize: Fonts.sizeRegular - 1,
                fontWeight: FontWeight.w700,
                color: colorsecondary,
              ),
            ),
          ),
      ],
    ),
  );
}

/// Blue "Available Balance" card; [actions] adds the buttons row.
class WalletBalanceCard extends StatelessWidget {
  const WalletBalanceCard({super.key, required this.balance, this.actions});
  final num balance;
  final Widget? actions;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
    decoration: BoxDecoration(
      gradient: primaryGradient,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Stack(
      children: [
        // Stand-in for the 3D wallet artwork in the design.
        Positioned(
          right: 4,
          top: 0,
          child: AppIcon(
            CommonImages.wallet_balance,
            size: 64,
            color: Colors.white.withValues(alpha: 0.22),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppLocalizedText(
              'wallet_available_balance'.tr(),
              style: const TextStyle(
                color: Colors.white,
                fontSize: Fonts.sizeRegular - 1,
              ),
            ),
            const SizedBox(height: 2),
            AppLocalizedText(
              signedRupees(balance),
              translate: false,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w700,
              ),
            ),
            AppLocalizedText(
              'wallet_balance_sources'.tr(),
              style: const TextStyle(
                color: Colors.white,
                fontSize: Fonts.sizeRegular - 1,
              ),
            ),
            if (actions != null) ...[const SizedBox(height: 10), actions!],
          ],
        ),
      ],
    ),
  );
}

class TransactionTile extends StatelessWidget {
  const TransactionTile({super.key, required this.transaction, this.onTap});
  final WalletTransaction transaction;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, color, background) = transactionStyle(transaction.type);
    final status = transactionStatus(transaction);
    final duesLine = transactionDuesLine(transaction);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            WalletIconBadge(icon: icon, color: color, background: background),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: AppLocalizedText(
                          transactionTitle(transaction),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: Fonts.sizeRegular + 0.5,
                            fontWeight: FontWeight.w600,
                            color: colorregulartext,
                          ),
                        ),
                      ),
                      // DA-10: how this trip was charged.
                      if (transaction.earningMode case final mode?) ...[
                        const SizedBox(width: 6),
                        EarningModeChip(mode: mode),
                      ],
                    ],
                  ),
                  const SizedBox(height: 1),
                  AppLocalizedText(
                    transactionSubtitle(transaction),
                    translate: false,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 9.5, color: colorRegularSubText),
                  ),
                  AppLocalizedText(
                    transactionDate(transaction.at),
                    translate: false,
                    style: TextStyle(fontSize: 7.5, color: colorRegularSubText),
                  ),
                  if (duesLine != null)
                    AppLocalizedText(
                      duesLine,
                      translate: false,
                      style: TextStyle(
                        fontSize: 7.5,
                        fontWeight: FontWeight.w600,
                        color: colorRegularSubText,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                AppLocalizedText(
                  signedAmount(transaction),
                  translate: false,
                  style: TextStyle(
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w600,
                    color: transaction.isCredit ? walletCredit : walletDebit,
                  ),
                ),
                if (status case (final label, final statusColor))
                  AppLocalizedText(
                    label.tr(),
                    translate: false,
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                      color: statusColor,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// DA-10: "Mode A" / "Mode B" on an earnings row.
class EarningModeChip extends StatelessWidget {
  const EarningModeChip({super.key, required this.mode});
  final EarningMode mode;

  @override
  Widget build(BuildContext context) {
    final color = mode == EarningMode.b ? colorStatusGreen : colorsecondary;
    return Container(
      key: ValueKey('earning-mode-${mode.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: AppLocalizedText(
        mode.label,
        translate: false,
        style: TextStyle(
          fontSize: Fonts.sizeRegular - 2,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

/// DA-10: weekly "Commission saved vs Mode A: ₹X".
class CommissionSavedCard extends StatelessWidget {
  const CommissionSavedCard({super.key, required this.amount});
  final num amount;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('commission-saved'),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: themed(0xFFE7F6EC),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: [
        Icon(Icons.savings_outlined, color: colorStatusGreen, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: AppLocalizedText(
            'wallet_commission_saved'.tr(args: ['₹${formatRupees(amount)}']),
            translate: false,
            style: TextStyle(
              fontSize: Fonts.sizeRegular + 0.5,
              fontWeight: FontWeight.w700,
              color: colorStatusGreen,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Red "Total Outstanding" card.
class TotalOutstandingCard extends StatelessWidget {
  const TotalOutstandingCard({super.key, required this.amount});
  final num amount;

  @override
  Widget build(BuildContext context) => WalletCard(
    color: walletDuesBackground,
    padding: const EdgeInsets.all(10),
    child: Row(
      children: [
        WalletIconBadge(
          icon: Icons.account_balance_wallet_outlined,
          color: walletDebit,
          background: colorSurface,
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLocalizedText(
                'wallet_total_outstanding'.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeRegular + 0.5,
                  fontWeight: FontWeight.w600,
                  color: colorregulartext,
                ),
              ),
              AppLocalizedText(
                'wallet_outstanding_reason'.tr(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 7.5, color: colorRegularSubText),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        AppLocalizedText(
          '-₹${formatRupees(amount, decimals: true)}',
          translate: false,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: walletDebit,
          ),
        ),
      ],
    ),
  );
}

/// Grey "(!) text" line, e.g. the negative limit.
class WalletInfoLine extends StatelessWidget {
  const WalletInfoLine(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(
        Icons.error_outline_rounded,
        size: 17,
        color: color ?? colorRegularSubText,
      ),
      const SizedBox(width: 6),
      Expanded(
        child: AppLocalizedText(
          text,
          translate: false,
          style: TextStyle(
            fontSize: Fonts.sizeRegular - 1,
            color: colorRegularSubText,
          ),
        ),
      ),
    ],
  );
}

/// Icon + bold title + text, used for notes ("Settle your dues…").
class WalletNoteCard extends StatelessWidget {
  const WalletNoteCard({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    required this.body,
    this.trailing,
  });
  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String body;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => WalletCard(
    padding: const EdgeInsets.all(10),
    child: Row(
      children: [
        WalletIconBadge(
          icon: icon,
          color: iconColor,
          background: iconBackground,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            // Only as tall as its text, e.g. pinned at a screen's bottom.
            mainAxisSize: MainAxisSize.min,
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
              const SizedBox(height: 1),
              AppLocalizedText(
                body.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeRegular - 1,
                  color: colorRegularSubText,
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
      ],
    ),
  );
}

/// Avatar placeholder for a person (no photo in the data yet).
class WalletAvatar extends StatelessWidget {
  const WalletAvatar({super.key, this.size = 38});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: themed(0xFFF0F3FF),
      borderRadius: BorderRadius.circular(5),
    ),
    child: AppIcon(CommonImages.User, color: colorsecondary, size: size * 0.6),
  );
}

/// Name, vehicle and order id row; [trailing] sits on the right.
class WalletPartyHeader extends StatelessWidget {
  const WalletPartyHeader({
    super.key,
    required this.party,
    required this.trailing,
    this.showRole = false,
    this.showOrder = true,
  });
  final WalletParty party;
  final Widget trailing;
  final bool showRole;
  final bool showOrder;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const WalletAvatar(),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showRole)
              AppLocalizedText(
                'wallet_driver'.tr(),
                style: TextStyle(fontSize: 7.5, color: colorRegularSubText),
              ),
            Row(
              children: [
                Flexible(
                  child: AppLocalizedText(
                    party.name,
                    translate: false,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular + 1,
                      fontWeight: FontWeight.w700,
                      color: colorregulartext,
                    ),
                  ),
                ),
                if (party.rating != null) ...[
                  const SizedBox(width: 4),
                  AppIcon(
                    CommonImages.Star,
                    size: 12,
                    color: themed(0xFFFFB800),
                  ),
                  AppLocalizedText(
                    ' ${party.rating} (${party.trips} Trips)',
                    translate: false,
                    style: TextStyle(fontSize: 8, color: colorRegularSubText),
                  ),
                ],
              ],
            ),
            AppLocalizedText(
              party.vehicle,
              translate: false,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 8, color: colorRegularSubText),
            ),
            if (showOrder)
              AppLocalizedText(
                party.orderId,
                translate: false,
                style: TextStyle(fontSize: 8, color: colorRegularSubText),
              ),
          ],
        ),
      ),
      const SizedBox(width: 8),
      trailing,
    ],
  );
}

/// Pickup and drop: a dot each joined by a dashed line (the app's standard
/// route design), with the time below. Nothing shows for a stop the server
/// sent no address for; with neither, only the time.
class WalletRoute extends StatelessWidget {
  const WalletRoute({super.key, required this.party});
  final WalletParty party;

  @override
  Widget build(BuildContext context) {
    final from = party.from.trim();
    final to = party.to.trim();
    final text = TextStyle(
      fontSize: Fonts.sizeRegular - 1,
      fontWeight: FontWeight.w600,
      color: colorregulartext,
    );
    Widget address(String value) => AppLocalizedText(
      value,
      translate: false,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: text,
    );
    Widget dot(Color color) => Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        border: Border.all(color: color.withValues(alpha: 0.25), width: 2.5),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (from.isNotEmpty || to.isNotEmpty)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 12,
                  child: Column(
                    children: [
                      const SizedBox(height: 2),
                      dot(colorsecondary),
                      Expanded(
                        child: CustomPaint(
                          painter: _WalletDashedLine(themed(0xFFD0D0D0)),
                          size: const Size(12, double.infinity),
                        ),
                      ),
                      dot(walletDebit),
                      const SizedBox(height: 2),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      address(from.isEmpty ? '—' : from),
                      const SizedBox(height: 10),
                      address(to.isEmpty ? '—' : to),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (party.when.isNotEmpty) ...[
          const SizedBox(height: 6),
          AppLocalizedText(
            party.when,
            translate: false,
            style: TextStyle(fontSize: 7.5, color: colorRegularSubText),
          ),
        ],
      ],
    );
  }
}

class _WalletDashedLine extends CustomPainter {
  const _WalletDashedLine(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (var y = 2.0; y < size.height - 2; y += 6) {
      canvas.drawLine(
        Offset(size.width / 2, y),
        Offset(size.width / 2, (y + 3).clamp(0, size.height - 2)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WalletDashedLine old) => old.color != color;
}

/// Small coloured status pill ("Dues", "Finished", "Delivered").
class WalletPill extends StatelessWidget {
  const WalletPill(this.text, {super.key, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(4),
    ),
    child: AppLocalizedText(
      text.tr(),
      style: TextStyle(fontSize: 8, fontWeight: FontWeight.w600, color: color),
    ),
  );
}

/// Outlined row with an icon, title, optional subtitle and chevron.
class WalletOptionTile extends StatelessWidget {
  const WalletOptionTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.selected = false,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(8),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: selected ? colorsecondary : themed(0xFFDADADA),
          width: selected ? 1.4 : 1,
        ),
      ),
      child: Row(
        children: [
          WalletIconBadge(
            icon: icon,
            color: themed(0xFF4A5677),
            background: themed(0xFFEDEFF5),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLocalizedText(
                  title.tr(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    fontWeight: FontWeight.w600,
                    color: colorregulartext,
                  ),
                ),
                if (subtitle != null)
                  AppLocalizedText(
                    subtitle!.tr(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular - 1.5,
                      color: colorRegularSubText,
                    ),
                  ),
              ],
            ),
          ),
          Icon(
            selected ? Icons.check_circle_rounded : Icons.chevron_right_rounded,
            size: 20,
            color: selected ? colorsecondary : colorregulartext,
          ),
        ],
      ),
    ),
  );
}

/// Grey dashed rule between a breakdown and its total.
class WalletDashedDivider extends StatelessWidget {
  const WalletDashedDivider({super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const dash = 8.0, gap = 5.0;
      final count = (constraints.maxWidth / (dash + gap)).floor();
      return Row(
        children: [
          for (var i = 0; i < count; i++) ...[
            Container(width: dash, height: 1, color: themed(0xFFBDBDBD)),
            if (i < count - 1) const SizedBox(width: gap),
          ],
        ],
      );
    },
  );
}
