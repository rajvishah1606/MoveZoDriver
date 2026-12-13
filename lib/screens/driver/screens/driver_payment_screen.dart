import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../models/driver_delivery.dart';
import '../widgets/driver_components.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';
import '../../../core/constants/design_metrics.dart';

class DriverPaymentScreen extends StatefulWidget {
  const DriverPaymentScreen({super.key, this.delivery = DriverDelivery.sample});

  final DriverDelivery delivery;

  @override
  State<DriverPaymentScreen> createState() => _DriverPaymentScreenState();
}

class _DriverPaymentScreenState extends State<DriverPaymentScreen> {
  bool _hasGst = true;

  String _money(int amount) {
    final value = amount.toString();
    if (value.length <= 3) return '₹$value';
    return '₹${value.substring(0, value.length - 3)},${value.substring(value.length - 3)}';
  }

  @override
  Widget build(BuildContext context) {
    final delivery = widget.delivery;
    return Scaffold(
      backgroundColor: colorbackground,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(25, 0, 25, 18),
                child: Column(
                  children: [
                    DriverPageHeader(
                      title: 'payment'.tr(),
                      // HIDDEN(upi): UPI QR collection, to be finished later.
                      // subtitle: 'secure_upi_payment'.tr(),
                      subtitle: 'collect_payment_subtitle'.tr(),
                    ),
                    _deliveryCard(delivery),
                    const SizedBox(height: 14),
                    _fareBreakdown(delivery),
                    const SizedBox(height: 12),
                    DriverSurfaceCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          Checkbox(
                            value: _hasGst,
                            onChanged: (value) =>
                                setState(() => _hasGst = value ?? false),
                            activeColor: colorsecondary,
                            visualDensity: VisualDensity.compact,
                            side: BorderSide(color: themed(0xFFB9B9B9)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          const AppLocalizedText(
                            'I Have GST No. ?',
                            style: TextStyle(
                              fontSize: Fonts.sizeRegular,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_hasGst) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.symmetric(horizontal: 12),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: themed(0xFFF4F4F4),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: AppLocalizedText(
                          delivery.gstin,
                          style: TextStyle(
                            color: themed(0xFF4A4A4A),
                            fontSize: Fonts.sizeRegular,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                    // HIDDEN(upi): UPI QR collection, to be finished later.
                    // const SizedBox(height: 14),
                    // DriverSurfaceCard(
                    // padding: EdgeInsets.zero,
                    // child: DriverActionRow(
                    // icon: Icons.qr_code_rounded,
                    // title: 'upi_qr'.tr(),
                    // ),
                    // ),
                  ],
                ),
              ),
            ),
            _paymentBar(delivery),
          ],
        ),
      ),
    );
  }

  Widget _deliveryCard(DriverDelivery delivery) {
    return DriverSurfaceCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: themed(0xFFECE8E2),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: AppIcon(
                  CommonImages.tabler_truck,
                  color: themed(0xFF5D5146),
                  size: 22,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppLocalizedText(
                      delivery.customerName,
                      style: const TextStyle(
                        fontSize: Fonts.sizeBold,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    AppLocalizedText(
                      delivery.vehicle,
                      style: TextStyle(
                        color: themed(0xFF747474),
                        fontSize: Fonts.sizeRegular,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AppLocalizedText(
                    delivery.orderId,
                    style: const TextStyle(
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: themed(0xFFE6F5DB),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: AppLocalizedText(
                      'Arrived',
                      style: TextStyle(
                        color: themed(0xFF61A143),
                        fontSize: Fonts.sizeRegular,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, color: themed(0xFFF0F0F0)),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppLocalizedText(
                      'Delivering To',
                      style: TextStyle(
                        color: themed(0xFF777777),
                        fontSize: Fonts.sizeRegular,
                      ),
                    ),
                    const SizedBox(height: 3),
                    AppLocalizedText(
                      delivery.destination,
                      style: const TextStyle(
                        fontSize: Fonts.sizeBold,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    AppLocalizedText(
                      'Arrive Time',
                      style: TextStyle(
                        color: themed(0xFF777777),
                        fontSize: Fonts.sizeRegular,
                      ),
                    ),
                    const SizedBox(height: 2),
                    AppLocalizedText(
                      delivery.arrivalTime,
                      style: TextStyle(
                        color: colorsecondary,
                        fontSize: Fonts.sizeBold,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AppLocalizedText(
                    'Trip Distance',
                    style: TextStyle(
                      color: themed(0xFF777777),
                      fontSize: Fonts.sizeRegular,
                    ),
                  ),
                  const SizedBox(height: 3),
                  AppLocalizedText(
                    delivery.distance,
                    style: TextStyle(
                      color: colorsecondary,
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          const DeliveryProgress(),
        ],
      ),
    );
  }

  Widget _fareBreakdown(DriverDelivery delivery) {
    // A charge the trip doesn't have (no fuel charge, no coupon) has no row.
    final rows = [
      ('Base Fare', delivery.baseFare, false),
      ('Fuel Charge', delivery.fuelCharge, false),
      ('Toll Charge', delivery.tollCharge, false),
      ('Platform', delivery.platformFee, false),
      ('GST (18%)', delivery.gst, false),
      ('Smart Return Saver', delivery.smartReturnSaving, true),
      ('Wait & Save (15% Off)', delivery.waitAndSave, true),
      ('Coupon', delivery.coupon, true),
    ].where((row) => row.$2 != 0).toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: themedInk(0xFF181818),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const AppIcon(
                CommonImages.Document,
                color: Colors.white,
                size: 15,
              ),
              const SizedBox(width: 7),
              AppLocalizedText(
                'fare_breakdown'.tr(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...rows.map(
            (row) => Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                children: [
                  Expanded(
                    child: AppLocalizedText(
                      row.$1,
                      style: TextStyle(
                        color: const Color(0xFFD0D0D0),
                        fontSize: Fonts.sizeRegular,
                      ),
                    ),
                  ),
                  AppLocalizedText(
                    '${row.$3 ? '-' : ''}${_money(row.$2)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: Fonts.sizeRegular,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(vertical: 5),
            child: Divider(height: 1, color: Color(0xFF4A4A4A)),
          ),
          Row(
            children: [
              Expanded(
                child: AppLocalizedText(
                  'total_fare'.tr(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              AppLocalizedText(
                _money(delivery.totalFare),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _paymentBar(DriverDelivery delivery) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 11, 16, 12),
      decoration: BoxDecoration(
        color: colorSurface,
        boxShadow: [
          BoxShadow(
            color: Color(0x10000000),
            blurRadius: 12,
            offset: Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppLocalizedText(
                  'receivable_amount'.tr(),
                  style: TextStyle(
                    color: themed(0xFF777777),
                    fontSize: Fonts.sizeRegular,
                  ),
                ),
                const SizedBox(height: 2),
                AppLocalizedText(
                  _money(delivery.totalFare),
                  style: const TextStyle(
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 34,
            child: ElevatedButton(
              onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: AppLocalizedText('payment_received_message'.tr()),
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: colorsecondary,
                foregroundColor: colorWhite,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    DesignMetrics.buttonRadius,
                  ),
                ),
              ),
              child: Row(
                children: [
                  AppLocalizedText(
                    'received'.tr(),
                    style: const TextStyle(
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 7),
                  const Icon(Icons.arrow_forward_rounded, size: 15),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
