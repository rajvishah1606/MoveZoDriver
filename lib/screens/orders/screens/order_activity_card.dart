import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/core/constants/color_constant.dart';
import 'package:movezodriver/core/constants/common_images.dart';

import '../../trip_module/models/trip_offer_data.dart';
import '../../trip_module/widgets/trip_status_track.dart';
import 'order_route_addresses.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:movezodriver/core/constants/design_metrics.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';

final orderBlue = themed(0xFF1648FF);
Color get walletEarned => themed(0xFF16A34A);
final orderGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [orderBlue, themed(0xFF262AC1)],
);

/// Orders-only presentation; trip verification screens keep their own cards.
///
/// Laid out on the Figma order card (`Activity Box`, live tracking): 10px
/// padding all round, a 38px avatar, dividers with 10px above and below, a
/// 35px call / chat pair with 23px icons, and a 10px rhythm down to the
/// progress track.
class OrderActivityCard extends StatelessWidget {
  const OrderActivityCard({
    super.key,
    required this.offer,
    required this.orderId,
    required this.status,
    required this.step,
    required this.onTap,
    this.earnings,
    this.cancelled = false,
    this.addressLines = 2,
    this.countdownTo,
    this.onCountdownEnd,
  });

  /// Upcoming jobs: the scheduled start to count down to.
  final DateTime? countdownTo;

  /// Called once when the countdown reaches zero.
  final VoidCallback? onCountdownEnd;

  /// Lines for each of the pickup and drop addresses.
  final int addressLines;

  /// Finished jobs: what the driver earned (e.g. "₹880"); empty shows the
  /// row without an amount.
  final String? earnings;

  /// Finished jobs that were cancelled: a red status.
  final bool cancelled;

  final TripOfferData offer;
  final String orderId;
  final String status;
  final int step;
  final VoidCallback onTap;

  static const _pad = 10.0;
  static const _action = 35.0;
  static const _actionIcon = 23.0;

  /// "Today • 2:15 PM" / "Tomorrow • …" / "Fri, 26 Sep • …": when the
  /// pickup is scheduled.
  String? _scheduleLine() {
    final at = offer.scheduledAt;
    if (at == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final days = DateTime(at.year, at.month, at.day).difference(today).inDays;
    final day = switch (days) {
      0 => 'orders_today'.tr(),
      1 => 'orders_tomorrow'.tr(),
      _ => DateFormat('EEE, d MMM').format(at),
    };
    return '$day • ${TripOfferData.clockLabel(at)}';
  }

  @override
  Widget build(BuildContext context) {
    final schedule = _scheduleLine();
    final pickupTime = offer.pickupTimeLabel;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(_pad),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            OrderCardHeader(
              name: offer.customerName,
              imageUrl: offer.customerImage,
              vehicle: offer.vehicleType,
              orderId: orderId,
              status: status,
              cancelled: cancelled,
            ),
            if (countdownTo != null) ...[
              const OrderCardDivider(),
              OrderCountdown(target: countdownTo!, onEnd: onCountdownEnd),
            ],
            const OrderCardDivider(),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      OrderRouteAddresses(
                        pickup: offer.pickupAddress,
                        drop: offer.dropAddress,
                        stops: offer.stopAddresses,
                        fontWeight: FontWeight.w700,
                        maxLines: addressLines,
                      ),
                      if (schedule != null) ...[
                        const SizedBox(height: 4),
                        AppLocalizedText(
                          schedule,
                          translate: false,
                          style: TextStyle(
                            fontSize: Fonts.sizeCaption,
                            color: colorRegularSubText,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Selecting the order resumes its existing trip actions.
                _actionButton(CommonImages.Phone, orderBlue),
                const SizedBox(width: 4),
                _actionButton(CommonImages.Chat_Dots, themed(0xFF191919)),
              ],
            ),
            if (earnings != null) ...[
              const OrderCardDivider(),
              Row(
                children: [
                  Icon(
                    cancelled
                        ? Icons.cancel_outlined
                        : Icons.account_balance_wallet_outlined,
                    size: 15,
                    color: cancelled ? themed(0xFFD32F2F) : walletEarned,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: AppLocalizedText(
                      (cancelled ? 'orders_cancelled' : 'orders_earned').tr(),
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular,
                        color: colorRegularSubText,
                      ),
                    ),
                  ),
                  if (earnings!.isNotEmpty)
                    AppLocalizedText(
                      earnings!,
                      translate: false,
                      style: TextStyle(
                        fontSize: Fonts.sizeBold,
                        fontWeight: FontWeight.w700,
                        color: cancelled ? colorRegularSubText : walletEarned,
                      ),
                    ),
                ],
              ),
            ],
            const OrderCardDivider(),
            // Pick-Up Time on the left, Trip Distance on the right.
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (pickupTime != '—')
                  _metric('Pick-Up Time', pickupTime, false)
                else
                  const SizedBox.shrink(),
                _metric('Trip Distance', offer.orderDistance, true),
              ],
            ),
            // Figma: 10px below the metrics to the 3px track, whose 11px
            // marker starts 4px above it; the labels sit 10px below it.
            const SizedBox(height: 6),
            TripStatusTrack(step: step, lastStep: 4),
            const SizedBox(height: 6),
            TripStepLabels(
              labels: const [
                'Booked',
                'Assigned',
                'In Transit',
                'Arrived',
                'Delivered',
              ],
              step: step,
            ),
          ],
        ),
      ),
    );
  }

  /// A 35px call / chat button with a 23px icon (Figma: 6px inset).
  Widget _actionButton(String icon, Color color) => Container(
    width: _action,
    height: _action,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
    ),
    child: Image.asset(
      icon,
      width: _actionIcon,
      height: _actionIcon,
      color: Colors.white,
    ),
  );

  Widget _metric(String label, String value, bool end) => Column(
    crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
    children: [
      AppLocalizedText(
        label,
        style: TextStyle(
          fontSize: Fonts.sizeCaption,
          color: colorRegularSubText,
        ),
      ),
      const SizedBox(height: 2),
      AppLocalizedText(
        value,
        style: TextStyle(
          fontSize: Fonts.sizeRegular,
          color: orderBlue,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

/// Figma order-card divider: 1.2px with 10px above and below.
class OrderCardDivider extends StatelessWidget {
  const OrderCardDivider({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Divider(height: 1.2, thickness: 1.2, color: themed(0xFFF0F0F0)),
  );
}

/// The top row shared by every order card: a 38px avatar, the customer and
/// vehicle, and the booking id over a status chip (Figma: 10px between the
/// avatar and the text, 3px between the id and the chip).
class OrderCardHeader extends StatelessWidget {
  const OrderCardHeader({
    super.key,
    required this.name,
    required this.imageUrl,
    required this.vehicle,
    required this.orderId,
    required this.status,
    this.cancelled = false,
  });

  final String name;
  final String imageUrl;
  final String vehicle;
  final String orderId;
  final String status;

  /// A red status instead of the green one.
  final bool cancelled;

  static const avatarSize = 38.0;

  /// The person shown when there is no photo, smaller than its tile.
  static const _placeholderSize = 20.0;

  Widget get _placeholder => Center(
    child: AppIcon(
      CommonImages.nav_user,
      size: _placeholderSize,
      color: orderBlue,
    ),
  );

  @override
  Widget build(BuildContext context) => Row(
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          width: avatarSize,
          height: avatarSize,
          child: ColoredBox(
            color: themed(0xFFF0F1FF),
            child: imageUrl.isEmpty
                ? _placeholder
                : Image.network(
                    imageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _placeholder,
                  ),
          ),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppLocalizedText(
              name,
              translate: false,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: Fonts.sizeRegular,
                fontWeight: FontWeight.w700,
                color: themed(0xFF222222),
              ),
            ),
            const SizedBox(height: 1),
            AppLocalizedText(
              vehicle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: Fonts.sizeCaption,
                color: themed(0xFF777777),
              ),
            ),
          ],
        ),
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          AppLocalizedText(
            orderId,
            translate: false,
            style: TextStyle(
              fontSize: Fonts.sizeRegular,
              fontWeight: FontWeight.w700,
              color: themed(0xFF222222),
            ),
          ),
          const SizedBox(height: 3),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: cancelled ? themed(0xFFFDE4E4) : themed(0xFFDFF4D8),
              borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
            ),
            child: AppLocalizedText(
              status,
              style: TextStyle(
                color: cancelled ? themed(0xFFD32F2F) : themed(0xFF2BB500),
                fontSize: Fonts.sizeCaption,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    ],
  );
}

/// "Starts in 02:14:05", counting down to [target]. It is computed from the
/// wall clock on every tick (and on resume), so it stays accurate after the
/// app is closed and reopened.
class OrderCountdown extends StatefulWidget {
  const OrderCountdown({super.key, required this.target, this.onEnd});

  final DateTime target;
  final VoidCallback? onEnd;

  @override
  State<OrderCountdown> createState() => _OrderCountdownState();
}

class _OrderCountdownState extends State<OrderCountdown>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _ended = false;

  Duration get _left {
    final left = widget.target.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    WidgetsBinding.instance.addPostFrameCallback((_) => _tick(rebuild: false));
  }

  void _tick({bool rebuild = true}) {
    if (!mounted) return;
    if (_left == Duration.zero && !_ended) {
      _ended = true;
      _timer?.cancel();
      widget.onEnd?.call();
    }
    if (rebuild) setState(() {});
  }

  @override
  void didUpdateWidget(OrderCountdown old) {
    super.didUpdateWidget(old);
    if (old.target != widget.target) {
      _ended = false;
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _tick();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  String _format(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final days = d.inDays;
    final clock =
        '${two(d.inHours % 24)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
    return days > 0 ? '${days}d $clock' : clock;
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(Icons.timer_outlined, size: 15, color: orderBlue),
      const SizedBox(width: 6),
      Expanded(
        child: AppLocalizedText(
          'orders_starts_in'.tr(),
          style: TextStyle(
            fontSize: Fonts.sizeRegular,
            color: colorRegularSubText,
          ),
        ),
      ),
      AppLocalizedText(
        _format(_left),
        translate: false,
        style: TextStyle(
          fontSize: Fonts.sizeBold,
          fontWeight: FontWeight.w700,
          color: orderBlue,
        ),
      ),
    ],
  );
}
