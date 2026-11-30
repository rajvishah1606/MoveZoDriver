import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';

/// A multi-stop booking's stops between the pickup and the final drop,
/// numbered in order: "Stop 1 · Sargasan". Nothing without any.
class TripExtraStops extends StatelessWidget {
  const TripExtraStops({
    super.key,
    required this.addresses,
    this.padding = EdgeInsets.zero,
  });

  final List<String> addresses;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    if (addresses.isEmpty) return const SizedBox.shrink();
    return Padding(
      key: const ValueKey('trip-extra-stops'),
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, address) in addresses.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.radio_button_checked_rounded,
                    size: 13,
                    color: colorStatusAmber,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: AppLocalizedText(
                      'trip_stop_line'.tr(args: ['${index + 1}', address]),
                      translate: false,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular,
                        fontWeight: FontWeight.w600,
                        color: colorregulartext,
                      ),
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
