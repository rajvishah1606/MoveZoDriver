import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../constants/color_constant.dart';
import '../constants/common_font.dart';
import 'app_localized_text.dart';
import 'movezo_primary_button.dart';

/// Bottom sheet with a close button, an icon, a headline and a message;
/// used for payment results and the KYC review notice. [title], [message]
/// and [buttonLabel] are translation keys.
Future<void> showMovezoResultSheet(
  BuildContext context, {
  required IconData icon,
  required Color iconColor,
  String? amount,
  required String title,
  String? message,
  String? buttonLabel,
  VoidCallback? onButton,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: colorSurface,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
  ),
  builder: (sheetContext) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: IconButton(
              onPressed: () => Navigator.pop(sheetContext),
              icon: const Icon(Icons.close_rounded, size: 18),
              style: IconButton.styleFrom(
                side: BorderSide(color: themed(0xFFEDEDED)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
          ),
          Icon(icon, size: 56, color: iconColor),
          const SizedBox(height: 14),
          if (amount != null)
            AppLocalizedText(
              amount,
              translate: false,
              style: TextStyle(
                fontSize: Fonts.sizeDisplay,
                fontWeight: FontWeight.w700,
                color: colorsecondary,
              ),
            ),
          const SizedBox(height: 6),
          AppLocalizedText(
            title.tr(),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: Fonts.sizeTitle,
              fontWeight: FontWeight.w700,
              color: colorregulartext,
            ),
          ),
          if (message != null && message.isNotEmpty) ...[
            const SizedBox(height: 3),
            AppLocalizedText(
              message.tr(),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: Fonts.sizeRegular,
                color: colorRegularSubText,
              ),
            ),
          ],
          if (buttonLabel != null) ...[
            const SizedBox(height: 18),
            MovezoPrimaryButton(
              label: buttonLabel.tr(),
              onPressed: () {
                Navigator.pop(sheetContext);
                onButton?.call();
              },
            ),
          ],
        ],
      ),
    ),
  ),
);
