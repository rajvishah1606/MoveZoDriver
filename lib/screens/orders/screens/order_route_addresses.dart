import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:movezodriver/core/widgets/route_rail.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/core/constants/color_constant.dart';
import 'package:movezodriver/core/constants/common_font.dart';

/// The pickup and drop lines of an order card.
///
/// Drawn with the shared route dots ([RouteRailRow]).
class OrderRouteAddresses extends StatelessWidget {
  const OrderRouteAddresses({
    super.key,
    required this.pickup,
    required this.drop,
    this.fontWeight = FontWeight.w600,
    this.maxLines = 2,
    this.stops = const [],
  });
  final String pickup;
  final String drop;

  /// The stops between the pickup and the drop, in order.
  final List<String> stops;
  final FontWeight fontWeight;

  /// Lines per address before it is cut with "…".
  final int maxLines;

  /// Route lines in the order designs (9.5pt).
  static const _fontSize = Fonts.sizeRegular - 1.5;
  static const _lineHeight = 1.3;

  @override
  Widget build(BuildContext context) {
    // Pickup, every stop in order, then the drop.
    final rows = <(Color, String)>[
      (RouteDot.pickup, pickup),
      for (final (index, stop) in stops.indexed)
        (RouteDot.stop, 'trip_stop_line'.tr(args: ['${index + 1}', stop])),
      (RouteDot.drop, drop),
    ];
    return Column(
      children: [
        for (final (index, row) in rows.indexed)
          RouteRailRow(
            color: row.$1,
            lineHeight: _fontSize * _lineHeight,
            first: index == 0,
            last: index == rows.length - 1,
            spacing: 4,
            child: _text(row.$2),
          ),
      ],
    );
  }

  Widget _text(String address) => AppLocalizedText(
    address,
    translate: false,
    maxLines: maxLines,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: _fontSize,
      fontWeight: fontWeight,
      height: _lineHeight,
      color: colorregulartext,
    ),
  );
}
