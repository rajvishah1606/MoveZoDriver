import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../constants/color_constant.dart';
import '../constants/common_font.dart';
import '../constants/design_metrics.dart';
import 'app_localized_text.dart';
import 'movezo_primary_button.dart';
import 'movezo_sheet_close_button.dart';

/// A confirmation popup in the Figma popup style (`Frame 1331`, `Frame
/// 1329`): 20px side padding, a title and subtitle at the top-left with a
/// 32px close button at the top-right (25px from the top), 30px before the
/// content and 25px after it. Resolves to true when confirmed, false when
/// cancelled, closed or dismissed. All text arguments are translation keys.
Future<bool> showMovezoConfirmSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'cancel',
  bool showCancel = true,
}) async {
  final confirmed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // The Figma popups have no drag handle (the app theme turns one on).
    showDragHandle: false,
    backgroundColor: colorSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (sheetContext) => _ConfirmSheet(
      title: title,
      subtitle: subtitle,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      showCancel: showCancel,
    ),
  );
  return confirmed ?? false;
}

class _ConfirmSheet extends StatelessWidget {
  const _ConfirmSheet({
    required this.title,
    required this.subtitle,
    required this.message,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.showCancel,
  });

  final String title;
  final String? subtitle;
  final String message;
  final String confirmLabel;
  final String cancelLabel;

  /// False for a notice with a single button.
  final bool showCancel;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 25, 20, 25),
      child: Align(
        // Keeps the popup a phone-width column on tablets / landscape, and
        // only as tall as its content.
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: DesignMetrics.maxContentWidth,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppLocalizedText(
                          title.tr(),
                          style: TextStyle(
                            fontFamily: Fonts.satoshiBold,
                            fontSize: Fonts.sizeBold,
                            fontWeight: FontWeight.w700,
                            color: colorregulartext,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 3),
                          AppLocalizedText(
                            subtitle!.tr(),
                            style: TextStyle(
                              fontFamily: Fonts.satoshiRegular,
                              fontSize: Fonts.sizeRegular,
                              color: colorRegularSubText,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  MovezoSheetCloseButton(
                    onTap: () => Navigator.pop(context, false),
                  ),
                ],
              ),
              const SizedBox(height: 30),
              AppLocalizedText(
                message.tr(),
                style: TextStyle(
                  fontFamily: Fonts.satoshiRegular,
                  fontSize: Fonts.sizeRegular,
                  color: colorregulartext,
                ),
              ),
              const SizedBox(height: 25),
              Row(
                children: [
                  if (showCancel) ...[
                    Expanded(
                      child: SizedBox(
                        height: DesignMetrics.controlHeight,
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context, false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: colorregulartext,
                            side: BorderSide(color: colorsecondary),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                DesignMetrics.buttonRadius,
                              ),
                            ),
                          ),
                          child: AppLocalizedText(
                            cancelLabel.tr(),
                            style: TextStyle(
                              fontFamily: Fonts.satoshiBold,
                              fontSize: Fonts.sizeBold,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: MovezoPrimaryButton(
                      label: confirmLabel.tr(),
                      icon: null,
                      onPressed: () => Navigator.pop(context, true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
