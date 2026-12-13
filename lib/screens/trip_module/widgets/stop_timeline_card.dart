import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/common_images.dart';
import '../../../core/widgets/app_icon.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../models/trip_offer_data.dart';

/// The whole route of a multi-stop trip as one card: the pickup, every stop
/// and the final drop, with the stop being worked opened up. Without a
/// [current] stop the final drop is the one opened.
class StopTimelineCard extends StatelessWidget {
  const StopTimelineCard({
    super.key,
    required this.offer,
    required this.stops,
    required this.current,
    required this.onCall,
    required this.onChat,
  });

  final TripOfferData offer;
  final List<TripStop> stops;
  final TripStop? current;
  final VoidCallback onCall;
  final VoidCallback onChat;

  static final _green = themed(0xFF28AD00);
  static final _orange = themed(0xFFFF8D28);

  static TextStyle _title() => TextStyle(
    fontFamily: Fonts.satoshiBold,
    fontSize: Fonts.sizeRegular,
    fontWeight: FontWeight.w700,
    color: colorregulartext,
  );

  static TextStyle _sub() => TextStyle(
    fontFamily: Fonts.satoshiRegular,
    fontSize: Fonts.sizeRegular,
    height: 1.3,
    color: colorRegularSubText,
  );

  /// "Stop 2 • Priya Shah", or just "Stop 2" without a name.
  static String _heading(String kind, String name) =>
      name.isEmpty || name == '—' ? kind : '$kind • $name';

  Widget _chip(String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .15),
      borderRadius: BorderRadius.circular(4),
    ),
    child: AppLocalizedText(label, style: _title().copyWith(color: color)),
  );

  Widget _summary(String heading, String address) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AppLocalizedText(heading, translate: false, style: _title()),
      const SizedBox(height: 3),
      AppLocalizedText(
        address,
        translate: false,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: _sub(),
      ),
    ],
  );

  Widget _done(String heading, DateTime? completedAt, {bool skipped = false}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppLocalizedText(heading, translate: false, style: _title()),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              skipped
                  ? _chip('trip_stop_skipped'.tr(), colorRegularSubText)
                  : _chip('Completed', _green),
              if (!skipped && completedAt != null)
                AppLocalizedText(
                  'trip_stop_completed_at'.tr(
                    args: [
                      DateFormat('hh:mm a').format(completedAt).toUpperCase(),
                    ],
                  ),
                  translate: false,
                  style: _sub(),
                ),
            ],
          ),
        ],
      );

  Widget _action({
    required Key key,
    required String image,
    required VoidCallback onTap,
    Color? color,
  }) => InkWell(
    key: key,
    onTap: onTap,
    child: Container(
      width: 35,
      height: 35,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: color,
        gradient: color == null ? primaryGradient : null,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Image.asset(image, color: Colors.white),
    ),
  );

  /// The stop being worked, else the final drop.
  Widget _open() {
    final stop = current;
    // Name and number go together: a stop with its own number is never
    // shown as the customer.
    final receiver = stop?.receiverName ?? offer.receiverName;
    final phone = stop?.receiverPhone ?? offer.receiverPhone;
    final named = receiver.isNotEmpty && receiver != '—';
    final hasPhone = phone.isNotEmpty && phone != '—';
    final own = named || hasPhone;
    final name = named
        ? receiver
        : !hasPhone
        ? offer.customerName
        : stop == null
        ? 'recent_drop'.tr()
        : 'trip_stop_label'.tr(
            args: ['${stops.indexWhere((s) => s.id == stop.id) + 1}'],
          );
    final address = stop?.address ?? offer.dropAddress;
    final floor = stop?.floor ?? '';
    final avatar = AppIcon(CommonImages.User, color: colorsecondary);
    final vehicle = [
      offer.vehicleType,
      offer.upToWeightLabel,
    ].where((part) => part.isNotEmpty && part != '—').join(' • ');
    return Container(
      key: const ValueKey('trip-stop-details'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: themed(0xFFE6E6E6)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: SizedBox(
                  width: 38,
                  height: 38,
                  child: own || offer.customerImage.isEmpty
                      ? avatar
                      : Image.network(
                          offer.customerImage,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => avatar,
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
                      style: _title(),
                    ),
                    if (vehicle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      AppLocalizedText(
                        vehicle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _sub(),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              stop?.isArrived ?? false
                  ? _chip('Arrived', _green)
                  : _chip('On-Trip', _orange),
            ],
          ),
          Divider(height: 20, color: themed(0xFFEDEDED)),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppLocalizedText(address, translate: false, style: _sub()),
                    if (floor.isNotEmpty)
                      AppLocalizedText(
                        floor.toLowerCase().contains('floor')
                            ? floor
                            : '${'trip_stop_floor'.tr()}: $floor',
                        translate: false,
                        style: _sub(),
                      ),
                    if (named && !hasPhone)
                      AppLocalizedText(
                        'trip_stop_calls_customer'.tr(),
                        translate: false,
                        style: _sub().copyWith(color: _orange),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _action(
                key: const ValueKey('trip-stop-call'),
                image: CommonImages.Phone,
                onTap: onCall,
              ),
              const SizedBox(width: 4),
              _action(
                key: const ValueKey('trip-stop-chat'),
                image: CommonImages.Chat_Dots,
                color: themedInk(0xFF202020),
                onTap: onChat,
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pickupLabel = 'recent_pickup'.tr();
    final rows = <({Color dot, Widget child})>[
      (
        dot: _green,
        child: _done(
          _heading(pickupLabel, offer.pickupAddress.split(',').first.trim()),
          null,
        ),
      ),
      for (final (index, stop) in stops.indexed)
        if (stop.id == current?.id)
          (dot: _orange, child: _open())
        else if (stop.isDone)
          (
            dot: stop.status == 'skipped' ? colorRegularSubText : _green,
            child: _done(
              _heading(
                'trip_stop_label'.tr(args: ['${index + 1}']),
                stop.receiverName,
              ),
              stop.completedAt,
              skipped: stop.status == 'skipped',
            ),
          )
        else
          (
            dot: colorsecondary,
            child: _summary(
              _heading(
                'trip_stop_label'.tr(args: ['${index + 1}']),
                stop.receiverName,
              ),
              stop.address,
            ),
          ),
      if (current == null)
        (dot: _orange, child: _open())
      else
        (
          dot: colorsecondary,
          child: _summary(
            _heading('recent_drop'.tr(), offer.receiverName),
            offer.dropAddress,
          ),
        ),
    ];
    return Container(
      key: const ValueKey('trip-stop-timeline'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          for (final (index, row) in rows.indexed)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 12,
                    child: Stack(
                      alignment: Alignment.topCenter,
                      children: [
                        // The line joining the dots.
                        Positioned(
                          top: index == 0 ? 14 : 0,
                          bottom: index == rows.length - 1 ? null : 0,
                          height: index == rows.length - 1 ? 14 : null,
                          child: Container(width: 2, color: themed(0xFFEDECEF)),
                        ),
                        Positioned(
                          top: 8,
                          child: Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: row.dot,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        top: 6,
                        bottom: index == rows.length - 1 ? 0 : 10,
                      ),
                      child: row.child,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
