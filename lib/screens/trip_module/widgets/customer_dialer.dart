import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/widgets/app_localized_text.dart';
import '../models/trip_offer_data.dart';
import '../provider/trip_provider.dart';

/// Opens the phone's dialer with the customer's mobile number (a normal
/// call, not the masked call API). Without a number in the trip, it asks the
/// server for it (`POST /trips/{id}/call`). [phoneNumber] dials someone else
/// on the trip, e.g. the receiver. Returns `false` when there is no number or
/// the dialer could not be opened; a snackbar is shown in that case.
Future<bool> dialCustomer(
  BuildContext context, {
  required String tripId,
  Map<String, dynamic> offerData = const {},
  String? phoneNumber,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final trips = context.read<TripProvider>();
  String digits(String value) => value.replaceAll(RegExp(r'[^0-9+]'), '');
  var phone = digits(phoneNumber ?? '');
  if (phone.isEmpty) {
    final offer = TripOfferData(trips.dataForTrip(tripId, offerData));
    phone = digits(offer.customerPhone);
  }
  if (phone.isEmpty) {
    final contact = await trips.callCustomer(tripId);
    phone = digits(
      '${contact?['phone'] ?? contact?['phoneNumber'] ?? contact?['customerPhone'] ?? contact?['mobile'] ?? ''}',
    );
  }

  var opened = false;
  if (phone.isNotEmpty) {
    try {
      opened = await launchUrl(Uri(scheme: 'tel', path: phone));
    } catch (_) {
      opened = false;
    }
  }
  if (!opened) {
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: AppLocalizedText(
          (phone.isEmpty
                  ? 'customer_phone_unavailable'
                  : 'feedback_call_failed')
              .tr(),
        ),
      ),
    );
  }
  return opened;
}
