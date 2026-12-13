import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/design_metrics.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/movezo_confirm_sheet.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../trip_module/models/trip_offer_data.dart';
import '../../trip_module/provider/trip_provider.dart';
import '../../trip_module/screens/pickup_direction_screen.dart';
import '../driver_availability.dart';
import '../provider/driver_home_provider.dart';

/// Cancels only the queued trip [tripId], after asking, and says how it went.
/// True once it is cancelled. Used by Home's card and the Upcoming Order panel.
Future<bool> cancelQueuedOrder(BuildContext context, String tripId) async {
  final trips = context.read<TripProvider>();
  final home = context.read<DriverHomeProvider?>();
  final messenger = ScaffoldMessenger.of(context);
  final confirmed = await showMovezoConfirmSheet(
    context,
    title: 'queued_cancel_title',
    message: 'queued_cancel_body',
    confirmLabel: 'queued_cancel_confirm',
    cancelLabel: 'queued_cancel_keep',
  );
  if (!confirmed) return false;
  final cancelled = await trips.cancelQueuedTrip(tripId);
  // Never expected here, but the server's word counts.
  final until = trips.lastSuspendedUntil;
  if (until != null) await home?.suspend(until: until);
  final text = cancelled
      ? trips.lastCancelMessage ?? 'queued_cancel_done'.tr()
      : (trips.errorMessage ?? 'cant_reach_cancel_failed').tr();
  messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: cancelled ? Colors.green.shade700 : Colors.red.shade700,
      content: AppLocalizedText(text, translate: false),
    ),
  );
  return cancelled;
}

/// The trip accepted while another was in progress, on Home. It starts by
/// itself after the current delivery and its payment; with nothing in
/// progress, the driver can start it here.
class NextTripCard extends StatelessWidget {
  const NextTripCard({super.key});

  Future<void> _start(BuildContext context) async {
    final navigator = Navigator.of(context);
    final next = await context.read<TripProvider>().startNextTrip();
    final id = next == null
        ? ''
        : (next['tripId'] ?? next['id'] ?? '').toString();
    if (next == null || id.isEmpty) return;
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => PickupDirectionScreen(tripId: id, offerData: next),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<TripProvider>().nextTrip;
    if (data == null) return const SizedBox.shrink();
    final trips = context.read<TripProvider>();
    final queued = trips.nextTripQueued;
    final cancelling = trips.isCancellingQueued;
    final tripId = (data['tripId'] ?? data['id'] ?? '').toString();
    final offer = TripOfferData(data);
    final onTrip = DriverAvailability.hasLiveJob(context);
    final from = offer.pickupPlace;
    final to = offer.dropPlace;
    final route = [from, to].where((part) => part.isNotEmpty).join(' → ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Container(
        key: const ValueKey('home-next-trip'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colorSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colorsecondary.withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: AppLocalizedText(
                    'next_trip_title'.tr(),
                    translate: false,
                    style: TextStyle(
                      fontFamily: Fonts.satoshiBold,
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w700,
                      color: colorregulartext,
                    ),
                  ),
                ),
                if (offer.fare.isNotEmpty)
                  AppLocalizedText(
                    '₹${offer.fare}',
                    translate: false,
                    style: TextStyle(
                      fontFamily: Fonts.satoshiBold,
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w700,
                      color: colorsecondary,
                    ),
                  ),
              ],
            ),
            if (route.isNotEmpty) ...[
              const SizedBox(height: 6),
              AppLocalizedText(
                route,
                translate: false,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  color: colorregulartext,
                ),
              ),
            ],
            const SizedBox(height: 6),
            AppLocalizedText(
              (onTrip ? 'next_trip_waiting' : 'next_trip_ready').tr(),
              translate: false,
              style: TextStyle(
                fontSize: Fonts.sizeRegular - 1,
                color: colorRegularSubText,
              ),
            ),
            if (!onTrip) ...[
              const SizedBox(height: 12),
              MovezoPrimaryButton(
                key: const ValueKey('home-next-trip-start'),
                label: 'next_trip_start'.tr(),
                onPressed: () => _start(context),
              ),
            ],
            if (queued && tripId.isNotEmpty) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: DesignMetrics.controlHeight,
                child: OutlinedButton(
                  key: const ValueKey('home-next-trip-cancel'),
                  onPressed: cancelling
                      ? null
                      : () => cancelQueuedOrder(context, tripId),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colorregulartext,
                    side: BorderSide(color: colorsecondary),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        DesignMetrics.buttonRadius,
                      ),
                    ),
                  ),
                  child: cancelling
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : AppLocalizedText(
                          'queued_cancel_confirm'.tr(),
                          translate: false,
                          style: TextStyle(
                            fontFamily: Fonts.satoshiBold,
                            fontSize: Fonts.sizeBold,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
