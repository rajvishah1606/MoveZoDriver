import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/core/constants/color_constant.dart';
import 'package:movezodriver/core/constants/common_font.dart';

/// The pickup and drop lines of an order card.
///
/// Figma: a 5px blue dot for the pickup and a 5px red dot for the drop,
/// joined by a short dashed grey line, with the address 9px to the right of
/// each dot (14px from the left edge) and 4px between the two addresses.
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

  /// The pickup / drop dot (Figma "Ellipse 3": 5 × 5).
  static const _dot = 5.0;

  /// Dot to address text (Figma: text starts at x = 14, dot is 5 wide).
  static const _dotGap = 9.0;

  /// Between the pickup and drop addresses.
  static const _lineGap = 4.0;

  static final _pickupColor = themed(0xFF1648FF);
  static final _dropColor = themed(0xFFFF4052);

  @override
  Widget build(BuildContext context) {
    // The first line's height, so each dot sits at its address's first line
    // centre (and letters such as "y" keep their tails).
    final lineHeight =
        MediaQuery.textScalerOf(context).scale(_fontSize) * _lineHeight + 1;
    final dotInset = (lineHeight - _dot) / 2;
    Widget dot(Color color) => Container(
      width: _dot,
      height: _dot,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    // Pickup, every stop in order, then the drop: one dashed line through
    // all of them, however tall each address is.
    final rows = <(Color, String)>[
      (_pickupColor, pickup),
      for (final (index, stop) in stops.indexed)
        (themed(0xFFF2A100), 'trip_stop_line'.tr(args: ['${index + 1}', stop])),
      (_dropColor, drop),
    ];
    return Column(
      children: [
        for (final (index, row) in rows.indexed)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: _dot,
                  child: Column(
                    children: [
                      if (index == 0)
                        SizedBox(height: dotInset)
                      else
                        SizedBox(
                          height: dotInset,
                          child: const _DashedConnector(),
                        ),
                      dot(row.$1),
                      if (index < rows.length - 1)
                        const Expanded(
                          child: _DashedConnector(
                            key: ValueKey('order-route-connector'),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: _dotGap),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: index < rows.length - 1 ? _lineGap : 0,
                    ),
                    child: _text(row.$2),
                  ),
                ),
              ],
            ),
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

/// A 1px vertical dashed line, centred in its 5px rail.
class _DashedConnector extends StatelessWidget {
  const _DashedConnector({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: SizedBox(
      width: 1,
      child: CustomPaint(
        painter: _DashPainter(themed(0xFFD0D0D0)),
        child: const SizedBox.expand(),
      ),
    ),
  );
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.color);
  final Color color;

  static const _dash = 2.0;
  static const _gap = 2.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = size.width;
    for (var y = 0.0; y < size.height; y += _dash + _gap) {
      canvas.drawLine(
        Offset(size.width / 2, y),
        Offset(size.width / 2, (y + _dash).clamp(0, size.height)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}
