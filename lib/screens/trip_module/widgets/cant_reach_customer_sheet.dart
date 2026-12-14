import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/common_images.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../screens/trip_chat_screen.dart';
import 'customer_dialer.dart';

/// DA-16: "Can't Reach Customer" on Direction to Pickup: call or message
/// the customer.
///
/// There is no waiting timer or customer no-show cancellation here: no
/// cancellation compensation is given (owner decision, 29 Nov 2026).
class CantReachCustomerSheet extends StatefulWidget {
  const CantReachCustomerSheet({
    super.key,
    required this.tripId,
    this.offerData = const {},
  });

  final String tripId;
  final Map<String, dynamic> offerData;

  static Future<void> show(
    BuildContext context, {
    required String tripId,
    Map<String, dynamic> offerData = const {},
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: colorSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) =>
        CantReachCustomerSheet(tripId: tripId, offerData: offerData),
  );

  @override
  State<CantReachCustomerSheet> createState() => _CantReachCustomerSheetState();
}

class _CantReachCustomerSheetState extends State<CantReachCustomerSheet> {
  bool _calling = false;

  Future<void> _call() async {
    if (_calling) return;
    setState(() => _calling = true);
    await dialCustomer(
      context,
      tripId: widget.tripId,
      offerData: widget.offerData,
    );
    if (mounted) setState(() => _calling = false);
  }

  void _message() {
    final navigator = Navigator.of(context)..pop();
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => TripChatScreen(
          tripId: widget.tripId,
          orderId: '${widget.offerData['orderId'] ?? ''}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colorAppBarButtonBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: AppLocalizedText(
                    'cant_reach_title'.tr(),
                    style: TextStyle(
                      fontFamily: Fonts.satoshiBold,
                      fontSize: Fonts.sizeTitle,
                      fontWeight: FontWeight.w700,
                      color: colorregulartext,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close, color: colorregulartext),
                ),
              ],
            ),
            AppLocalizedText(
              'cant_reach_body'.tr(),
              style: TextStyle(
                fontSize: Fonts.sizeRegular,
                color: colorRegularSubText,
              ),
            ),
            const SizedBox(height: 16),
            _OptionTile(
              icon: CommonImages.Phone,
              title: 'cant_reach_call'.tr(),
              subtitle: 'cant_reach_call_sub'.tr(),
              loading: _calling,
              onTap: _calling ? null : _call,
            ),
            const SizedBox(height: 10),
            _OptionTile(
              icon: CommonImages.Chat_Dots,
              title: 'cant_reach_message'.tr(),
              subtitle: 'cant_reach_message_sub'.tr(),
              onTap: _message,
            ),
          ],
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.loading = false,
  });

  final String icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(10),
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colorAppBarButtonBorder),
      ),
      child: Row(
        children: [
          Image.asset(icon, color: colorsecondary, width: 22, height: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLocalizedText(
                  title,
                  style: TextStyle(
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w600,
                    color: colorregulartext,
                  ),
                ),
                AppLocalizedText(
                  subtitle,
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    color: colorRegularSubText,
                  ),
                ),
              ],
            ),
          ),
          if (loading)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Image.asset(
              CommonImages.Arrow_right,
              color: colorRegularSubText,
              width: 20,
              height: 20,
            ),
        ],
      ),
    ),
  );
}
