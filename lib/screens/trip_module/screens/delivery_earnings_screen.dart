import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/routes/app_pages.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../orders/screens/order_navigation.dart';
import '../models/trip_offer_data.dart';
import '../widgets/trip_components.dart';
import 'epod_invoice_screen.dart';
import '../../../core/constants/design_metrics.dart';

/// DA-21 last step: delivery done, and what the driver earned on it.
class DeliveryEarningsScreen extends StatefulWidget {
  const DeliveryEarningsScreen({
    super.key,
    required this.tripId,
    required this.offerData,
    this.proofPath,
  });

  final String tripId;
  final Map<String, dynamic> offerData;
  final String? proofPath;

  @override
  State<DeliveryEarningsScreen> createState() => _DeliveryEarningsScreenState();
}

class _DeliveryEarningsScreenState extends State<DeliveryEarningsScreen> {
  bool _leaving = false;

  /// A queued order starts now; otherwise the wallet opens.
  Future<void> _home() async {
    if (_leaving) return;
    setState(() => _leaving = true);
    if (await openNextTrip(context) || !mounted) return;
    Navigator.pushNamedAndRemoveUntil(
      context,
      Routes.driverWallet,
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final offer = TripOfferData(widget.offerData);
    return Scaffold(
      backgroundColor: colorbackground,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(25, 40, 25, 24),
          children: [
            Icon(
              Icons.check_circle_rounded,
              key: const ValueKey('delivery-complete-tick'),
              size: 72,
              color: colorStatusGreen,
            ),
            const SizedBox(height: 12),
            AppLocalizedText(
              'delivery_complete_title'.tr(),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: Fonts.satoshiBold,
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: colorregulartext,
              ),
            ),
            const SizedBox(height: 4),
            AppLocalizedText(
              'delivery_complete_body'.tr(),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: Fonts.sizeRegular + 1,
                color: colorRegularSubText,
              ),
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: colorSurface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  AppLocalizedText(
                    'delivery_you_earned'.tr(),
                    style: TextStyle(
                      fontSize: Fonts.sizeBold,
                      color: colorRegularSubText,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: AppLocalizedText(
                      '₹${offer.driverEarning}',
                      key: const ValueKey('delivery-earning'),
                      translate: false,
                      style: TextStyle(
                        fontSize: TripFareTotal.totalFontSize,
                        fontWeight: FontWeight.w800,
                        color: TripFareTotal.totalColor,
                      ),
                    ),
                  ),
                  if (offer.isPayOnDelivery) ...[
                    const SizedBox(height: 6),
                    AppLocalizedText(
                      'delivery_collected'.tr(args: ['₹${offer.fare}']),
                      translate: false,
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular,
                        color: colorRegularSubText,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              key: const ValueKey('delivery-earnings-home'),
              onPressed: _leaving ? null : _home,
              style: FilledButton.styleFrom(
                backgroundColor: colorsecondary,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    DesignMetrics.buttonRadius,
                  ),
                ),
              ),
              child: AppLocalizedText(
                'delivery_back_home'.tr(),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => EpodInvoiceScreen(
                    tripId: widget.tripId,
                    offerData: widget.offerData,
                    proofPath: widget.proofPath,
                  ),
                ),
              ),
              child: const AppLocalizedText('View Invoice / ePOD'),
            ),
          ],
        ),
      ),
    );
  }
}
