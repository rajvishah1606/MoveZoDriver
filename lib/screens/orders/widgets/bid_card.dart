import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../trip_module/models/trip_offer_data.dart';
import '../../trip_module/provider/trip_provider.dart';
import '../models/driver_bid.dart';
import '../screens/order_route_addresses.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';

/// One of the driver's open bids: "Your bid ₹13,420 · Customer reviewing ·
/// closes in 23 h", with Re-bid and Withdraw.
class BidCard extends StatelessWidget {
  const BidCard({super.key, required this.bid, this.addressLines = 2});
  final DriverBid bid;

  /// Lines for each of the pickup and drop addresses.
  final int addressLines;

  /// The one-line summary under the route.
  static String summary(DriverBid bid, {DateTime? now}) {
    final closesIn = bid.closesIn(now: now);
    return [
      'bid_card_your_bid'.tr(args: [bid.amountLabel]),
      'bid_status_reviewing'.tr(),
      if (closesIn != null) 'bid_closes_in'.tr(args: [closesIn]),
    ].join(' · ');
  }

  Future<void> _withdraw(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: AppLocalizedText('bid_withdraw_title'.tr()),
        content: AppLocalizedText('bid_withdraw_body'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: AppLocalizedText('cancel'.tr()),
          ),
          TextButton(
            key: const ValueKey('bid-withdraw-confirm'),
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
            child: AppLocalizedText('bid_withdraw'.tr()),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final result = await context.read<TripProvider>().withdrawBid(bid);
    if (!context.mounted) return;
    _message(
      context,
      result.sent
          ? 'bid_withdrawn'
          : (result.messageKey ?? 'bid_withdraw_failed'),
      error: !result.sent,
    );
  }

  static void _message(
    BuildContext context,
    String key, {
    bool error = false,
  }) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: AppLocalizedText(key.tr()),
        behavior: SnackBarBehavior.floating,
        backgroundColor: error ? Colors.red.shade700 : null,
      ),
    );

  @override
  Widget build(BuildContext context) => Padding(
    key: ValueKey('bid-card-${bid.id}'),
    // Figma bid card: 10px padding all round, a 38px tile 13px from the text.
    padding: const EdgeInsets.all(10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colorsecondary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6),
              ),
              child: AppIcon(
                CommonImages.Raise_Dispute,
                size: 20,
                color: colorsecondary,
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: OrderRouteAddresses(
                pickup: bid.pickup.isEmpty ? '—' : bid.pickup,
                drop: bid.drop.isEmpty ? '—' : bid.drop,
                fontWeight: FontWeight.w700,
                maxLines: addressLines,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        AppLocalizedText(
          summary(bid),
          translate: false,
          style: TextStyle(
            fontSize: Fonts.sizeRegular + 1,
            fontWeight: FontWeight.w600,
            color: colorregulartext,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                key: const ValueKey('bid-withdraw'),
                onPressed: () => _withdraw(context),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red.shade700,
                  side: BorderSide(color: Colors.red.shade300),
                  minimumSize: const Size(0, 38),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                child: AppLocalizedText(
                  'bid_withdraw'.tr(),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                key: const ValueKey('bid-rebid'),
                onPressed: () => showRebidSheet(context, bid),
                style: FilledButton.styleFrom(
                  backgroundColor: colorsecondary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 38),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                child: AppLocalizedText(
                  'bid_rebid'.tr(),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

/// The amount sheet for re-bidding [bid].
Future<void> showRebidSheet(BuildContext context, DriverBid bid) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: colorSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _RebidSheet(bid: bid),
    );

class _RebidSheet extends StatefulWidget {
  const _RebidSheet({required this.bid});
  final DriverBid bid;

  @override
  State<_RebidSheet> createState() => _RebidSheetState();
}

class _RebidSheetState extends State<_RebidSheet> {
  late final _amount = TextEditingController(
    text: widget.bid.amount.round().toString(),
  );
  String? _error;
  bool _sending = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final amount = num.tryParse(_amount.text.trim());
    if (amount == null || amount <= 0) {
      setState(() => _error = 'bid_enter_amount');
      return;
    }
    if (amount >= widget.bid.amount) {
      setState(() => _error = 'bid_rebid_lower');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final result = await context.read<TripProvider>().rebid(widget.bid, amount);
    if (!mounted) return;
    if (!result.sent) {
      setState(() {
        _sending = false;
        _error = result.messageKey ?? 'bid_failed';
      });
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: AppLocalizedText('bid_sent_message'.tr()),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) => Padding(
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
          'bid_rebid'.tr(),
          style: TextStyle(
            fontSize: Fonts.sizeBold + 4,
            fontWeight: FontWeight.w700,
            color: colorregulartext,
          ),
        ),
        const SizedBox(height: 4),
        AppLocalizedText(
          'bid_previous'.tr(
            args: [TripOfferData.formatAmount(widget.bid.amount)],
          ),
          style: TextStyle(
            fontSize: Fonts.sizeRegular + 1,
            color: colorRegularSubText,
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          key: const ValueKey('rebid-amount'),
          controller: _amount,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(7),
          ],
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: colorregulartext,
          ),
          decoration: InputDecoration(
            prefixText: '₹ ',
            labelText: 'bid_rebid_label'.tr(),
            errorText: _error?.tr(),
          ),
        ),
        const SizedBox(height: 14),
        MovezoPrimaryButton(
          label: 'bid_rebid'.tr(),
          loading: _sending,
          onPressed: _sending ? null : _send,
        ),
      ],
    ),
  );
}
