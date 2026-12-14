import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../constants/color_constant.dart';
import '../constants/common_font.dart';
import '../constants/design_metrics.dart';
import 'app_localized_text.dart';
import 'movezo_sheet_close_button.dart';

/// An information popup in the Figma popup style (`Frame 1331`): a close
/// button at the top-right (25px from the top, 20px from the sides), the
/// illustration 30px below it, then a centred title and message 15px under
/// the illustration, with 25px at the bottom. [image] is an asset path;
/// [title] and [message] are translation keys.
Future<void> showMovezoInfoSheet(
  BuildContext context, {
  required String image,
  double imageSize = 100,
  required String title,
  required String message,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  // The Figma popups have no drag handle (the app theme turns one on).
  showDragHandle: false,
  backgroundColor: colorSurface,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
  ),
  builder: (sheetContext) => _InfoSheet(
    image: image,
    imageSize: imageSize,
    title: title,
    message: message,
  ),
);

class _InfoSheet extends StatelessWidget {
  const _InfoSheet({
    required this.image,
    required this.imageSize,
    required this.title,
    required this.message,
  });

  final String image;
  final double imageSize;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 25, 20, 25),
      child: Align(
        // A phone-width column on tablets / landscape, and only as tall as
        // its content.
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: DesignMetrics.maxContentWidth,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: MovezoSheetCloseButton(
                  onTap: () => Navigator.pop(context),
                ),
              ),
              const SizedBox(height: 30),
              Image.asset(
                image,
                width: imageSize,
                height: imageSize,
                fit: BoxFit.contain,
              ),
              const SizedBox(height: 15),
              AppLocalizedText(
                title.tr(),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: Fonts.satoshiBold,
                  fontSize: Fonts.sizeTitle,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
              const SizedBox(height: 3),
              AppLocalizedText(
                message.tr(),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: Fonts.satoshiRegular,
                  fontSize: Fonts.sizeRegular,
                  height: 1.3,
                  color: colorRegularSubText,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
