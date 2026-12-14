import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/core/theme/app_palette.dart';
import '../../../core/constants/common_font.dart';
import '../models/trip_offer_data.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';

class PaymentFareCard extends StatelessWidget {
  const PaymentFareCard({super.key, required this.offer});
  final TripOfferData offer;

  @override
  Widget build(BuildContext context) {
    // The server's "Fare Adjustment" row is not shown on payment; the total
    // is the server's and stays as sent.
    final lines = [
      for (final line in offer.fareLines)
        if (!line.label
            .toLowerCase()
            .replaceAll('_', ' ')
            .contains('fare adjustment'))
          line,
    ];
    final style = TextStyle(
      fontFamily: Fonts.satoshiRegular,
      color: Colors.white,
      fontSize: Fonts.sizeRegular,
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: themedInk(0xFF121212),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const AppIcon(
                CommonImages.Document,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 8),
              AppLocalizedText(
                'Fare Breakdown',
                style: style.copyWith(
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (lines.isEmpty)
            AppLocalizedText(
              'Fare breakdown not provided',
              style: style.copyWith(color: Colors.white70),
            ),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(child: AppLocalizedText(line.label, style: style)),
                  AppLocalizedText(
                    '${line.amount < 0 ? '-' : ''}₹'
                    '${TripOfferData.formatAmount(line.amount.abs())}',
                    translate: false,
                    style: style,
                  ),
                ],
              ),
            ),
          // Server waiting charge, unless the rows already cover it.
          if (offer.waitingCharge case final waiting?
              when waiting.chargeRupees > 0 &&
                  !offer.hasCompleteFare &&
                  !lines.any(
                    (line) => line.label.toLowerCase().contains('waiting'),
                  ))
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(
                    child: AppLocalizedText(
                      'Waiting charge (pickup ${waiting.pickupMinutes} min, '
                      'drop ${waiting.dropMinutes} min)',
                      translate: false,
                      style: style,
                    ),
                  ),
                  AppLocalizedText(
                    '₹${TripOfferData.formatAmount(waiting.chargeRupees)}',
                    translate: false,
                    style: style,
                  ),
                ],
              ),
            ),
          // The design's dashed line above the total.
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: SizedBox(
              width: double.infinity,
              height: 1,
              child: CustomPaint(painter: _FareDashPainter()),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: AppLocalizedText('Total Fare', style: style)),
              // With a coupon, the total before it is shown crossed out.
              if (offer.fareBeforePromo case final before?)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: AppLocalizedText(
                    '₹$before',
                    translate: false,
                    style: style.copyWith(
                      color: Colors.white54,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                ),
              AppLocalizedText(
                offer.fare == '—' ? '—' : '₹${offer.fare}',
                style: style.copyWith(
                  fontSize: Fonts.sizeTitle,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FareDashPainter extends CustomPainter {
  const _FareDashPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white24
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 14) {
      canvas.drawLine(
        Offset(x, 0),
        Offset((x + 8).clamp(0, size.width), 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_FareDashPainter oldDelegate) => false;
}
