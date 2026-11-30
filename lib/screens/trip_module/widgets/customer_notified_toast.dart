import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';

/// DA-23: the moments a driver action sends the customer a push (the
/// backend sends it when the trip status changes).
enum CustomerPush {
  /// "Driver has arrived".
  arrivedAtPickup('customer_push_arrived_pickup'),

  /// "Your shipment is on the way".
  tripStarted('customer_push_trip_started'),

  /// "Driver at your drop location".
  arrivedAtDrop('customer_push_arrived_drop'),

  /// "Delivered! Rate your trip".
  delivered('customer_push_delivered');

  const CustomerPush(this.messageKey);
  final String messageKey;
}

/// DA-23: a brief chip so the partner knows the customer was notified.
abstract final class CustomerNotifiedToast {
  static const duration = Duration(seconds: 3);

  /// Shows on the app-wide messenger, so it stays visible across the
  /// navigation that usually follows.
  static void show(BuildContext context, CustomerPush push) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: ValueKey('customer-notified-${push.name}'),
          behavior: SnackBarBehavior.floating,
          duration: duration,
          backgroundColor: colorStatusGreen,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          content: Row(
            children: [
              const Icon(
                Icons.notifications_active_rounded,
                color: Colors.white,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppLocalizedText(
                  'customer_notified'.tr(args: [push.messageKey.tr()]),
                  translate: false,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: Fonts.sizeRegular + 1,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }
}
