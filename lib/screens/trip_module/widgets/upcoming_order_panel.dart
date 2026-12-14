import 'dart:async';
import 'dart:math' as math;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../driver/widgets/next_trip_card.dart';
import '../../orders/screens/order_activity_card.dart'
    show orderBlue, orderGradient;
import '../../settings/screens/help_support_screen.dart';
import '../models/trip_offer_data.dart';
import '../provider/trip_provider.dart';

/// Slides in the order queued behind the trip in progress, from the right
/// over the current screen. Its own route, so the phone's back button closes
/// it instead of reaching the locked trip below.
Future<void> showUpcomingOrder(BuildContext context) {
  unawaited(context.read<TripProvider>().refreshNextTrip());
  return Navigator.of(context).push<void>(
    RawDialogRoute<void>(
      barrierColor: Colors.transparent,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      transitionDuration: const Duration(milliseconds: 250),
      pageBuilder: (_, _, _) => const UpcomingOrderPanel(),
      // UpcomingOrderPanel animates its scrim and panel separately.
      transitionBuilder: (_, _, _, child) => child,
    ),
  );
}

/// The "Upcoming Order" panel: the queued order's route and earning, help,
/// and cancelling it without a penalty.
class UpcomingOrderPanel extends StatelessWidget {
  const UpcomingOrderPanel({super.key});

  /// The panel's share of the 402 px wide Figma frame, and its widest.
  static const _widthFactor = 329 / 402;
  static const _maxWidth = 400.0;

  @override
  Widget build(BuildContext context) {
    final animation = CurvedAnimation(
      parent: ModalRoute.of(context)!.animation!,
      curve: Curves.easeOut,
    );
    final width = math.min(
      MediaQuery.sizeOf(context).width * _widthFactor,
      _maxWidth,
    );
    final data = context.watch<TripProvider>().nextTrip;
    return Scaffold(
      backgroundColor: Colors.transparent,
      // The status bar stays clear, as in the design.
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Positioned.fill(
              child: FadeTransition(
                opacity: animation,
                child: GestureDetector(
                  key: const ValueKey('upcoming-order-scrim'),
                  onTap: () => Navigator.maybePop(context),
                  child: const ColoredBox(color: Color(0x73000000)),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(1, 0),
                  end: Offset.zero,
                ).animate(animation),
                child: Container(
                  key: const ValueKey('upcoming-order-panel'),
                  width: width,
                  height: double.infinity,
                  color: colorSurface,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _Header(),
                      Divider(height: 1, color: themed(0xFFEDECEF)),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(23, 20, 24, 24),
                          children: [
                            if (data == null)
                              Padding(
                                padding: const EdgeInsets.only(top: 40),
                                child: AppLocalizedText(
                                  'upcoming_order_empty'.tr(),
                                  translate: false,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: Fonts.sizeRegular,
                                    color: colorRegularSubText,
                                  ),
                                ),
                              )
                            else
                              _OrderCard(data: data),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(23, 20, 24, 20),
    child: Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: colorAppBarButtonBorder),
          ),
          child: IconButton(
            key: const ValueKey('upcoming-order-close'),
            onPressed: () => Navigator.maybePop(context),
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.chevron_left_rounded, size: 20),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: AppLocalizedText(
            'upcoming_order_title'.tr(),
            translate: false,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: Fonts.sizeTitle,
              fontWeight: FontWeight.w700,
              color: colorregulartext,
            ),
          ),
        ),
      ],
    ),
  );
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.data});
  final Map<String, dynamic> data;

  Future<void> _cancel(BuildContext context, String tripId) async {
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    final cancelled = await cancelQueuedOrder(context, tripId);
    if (!cancelled || route == null || !route.isActive) return;
    // The slot is free again, so a new request may already be on top.
    route.isCurrent ? navigator.pop() : navigator.removeRoute(route);
  }

  @override
  Widget build(BuildContext context) {
    final trips = context.watch<TripProvider>();
    final offer = TripOfferData(data);
    final tripId = (data['tripId'] ?? data['id'] ?? '').toString();
    final total = offer.totalKm ?? offer.tripLegKm;
    return Container(
      key: const ValueKey('upcoming-order-card'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F000000),
            offset: Offset(0, 4),
            blurRadius: 16,
          ),
        ],
      ),
      // Drawn over the header, so the outline runs round the card.
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: themed(0xFFCCCCCC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 6),
            decoration: BoxDecoration(gradient: orderGradient),
            child: Row(
              children: [
                Expanded(
                  child: AppLocalizedText(
                    total == null
                        ? ''
                        : 'job_total_km'.tr(
                            args: [TripOfferData.kmLabel(total)],
                          ),
                    translate: false,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: Fonts.sizeTitle,
                      fontWeight: FontWeight.w500,
                      color: Colors.white,
                    ),
                  ),
                ),
                AppLocalizedText(
                  offer.fare == '—' ? '—' : '₹${offer.fare}',
                  key: const ValueKey('upcoming-order-fare'),
                  translate: false,
                  style: const TextStyle(
                    fontSize: Fonts.sizeHeading,
                    height: 1.4,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(17, 8, 17, 8),
            child: Column(
              children: [
                _Stop(
                  label: 'request_pickup_side'.tr(),
                  color: orderBlue,
                  place: offer.pickupPlace,
                  address: offer.pickupAddress,
                  km: offer.pickupLegKm,
                  first: true,
                ),
                _Stop(
                  label: 'request_drop_side'.tr(),
                  color: themed(0xFFBA1A1A),
                  place: offer.dropPlace,
                  address: offer.dropAddress,
                  km: offer.tripLegKm,
                  first: false,
                ),
              ],
            ),
          ),
          const _Help(),
          // Free only while it waits behind the current trip.
          if (trips.nextTripQueued && tripId.isNotEmpty)
            _Cancel(
              busy: trips.isCancellingQueued,
              onTap: () => _cancel(context, tripId),
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

/// One end of the route; a line joins the pickup dot to the drop dot and a
/// divider separates the two.
class _Stop extends StatelessWidget {
  const _Stop({
    required this.label,
    required this.color,
    required this.place,
    required this.address,
    required this.km,
    required this.first,
  });

  final String label;
  final Color color;
  final String place;
  final String address;
  final double? km;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final line = Container(width: 2, color: themed(0xFFEDECEF));
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 12,
            child: Column(
              children: [
                // Level with the label, which sits below the divider on the
                // drop.
                SizedBox(height: first ? 8 : 15, child: first ? null : line),
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                if (first) Expanded(child: line),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!first) Divider(height: 1, color: themed(0xFFEDECEF)),
                SizedBox(height: first ? 4 : 12),
                AppLocalizedText(
                  [
                    label,
                    if (km != null) '(${TripOfferData.kmLabel(km!)})',
                  ].join(' '),
                  translate: false,
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    height: 16 / 12,
                    fontWeight: FontWeight.w500,
                    color: themed(0xFF5F5E5E),
                  ),
                ),
                AppLocalizedText(
                  address.isEmpty || address == '—' ? place : address,
                  translate: false,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: Fonts.sizeTitle,
                    height: 24 / 16,
                    fontWeight: FontWeight.w500,
                    color: themed(0xFF1A1C1C),
                  ),
                ),
                SizedBox(height: first ? 12 : 4),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Do you need any help?": opens Help & Support.
class _Help extends StatelessWidget {
  const _Help();

  @override
  Widget build(BuildContext context) => InkWell(
    key: const ValueKey('upcoming-order-help'),
    onTap: () => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const HelpSupportScreen()),
    ),
    child: Padding(
      padding: const EdgeInsets.all(6),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: iconSurface,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.call_rounded, size: 17, color: orderBlue),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLocalizedText(
                  'help_card_title'.tr(),
                  translate: false,
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
                const SizedBox(height: 2),
                AppLocalizedText(
                  'help_card_subtitle'.tr(),
                  translate: false,
                  style: TextStyle(
                    fontSize: Fonts.sizeCaption,
                    color: colorPlaceHolder,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          AppLocalizedText(
            'help_card_action'.tr(),
            translate: false,
            style: TextStyle(
              fontSize: Fonts.sizeRegular,
              fontWeight: FontWeight.w700,
              color: orderBlue,
            ),
          ),
        ],
      ),
    ),
  );
}

class _Cancel extends StatelessWidget {
  const _Cancel({required this.busy, required this.onTap});
  final bool busy;
  final VoidCallback onTap;

  static const _red = Color(0xFFFF383C);

  @override
  Widget build(BuildContext context) {
    final green = AppPalette.isDark
        ? colorStatusGreen
        : const Color(0xFF008009);
    return Column(
      children: [
        InkWell(
          key: const ValueKey('upcoming-order-cancel'),
          onTap: busy ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : AppLocalizedText(
                    'upcoming_order_cancel'.tr(),
                    translate: false,
                    style: const TextStyle(
                      fontSize: Fonts.sizeRegular,
                      fontWeight: FontWeight.w700,
                      color: _red,
                      decoration: TextDecoration.underline,
                      decorationColor: _red,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 2),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: green.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(40),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_circle_rounded, size: 12, color: green),
              const SizedBox(width: 3),
              Flexible(
                child: AppLocalizedText(
                  'upcoming_order_free_cancel'.tr(),
                  translate: false,
                  style: TextStyle(
                    fontSize: Fonts.sizeCaption,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
                    color: green,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
