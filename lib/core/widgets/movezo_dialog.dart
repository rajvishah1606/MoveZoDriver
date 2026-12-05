import 'package:flutter/material.dart';

import '../constants/color_constant.dart';
import '../constants/common_font.dart';
import '../constants/design_metrics.dart';
import 'app_localized_text.dart';
import 'movezo_primary_button.dart';
import 'movezo_sheet_close_button.dart';

/// One button of a [showMovezoDialog] popup. [label] is the text shown.
class MovezoDialogAction<T> {
  const MovezoDialogAction({
    required this.label,
    required this.value,
    this.primary = false,
    this.key,
  });

  final String label;

  /// What the popup resolves to when this button is pressed.
  final T value;

  /// The app's standard blue button; else the standard outlined one.
  final bool primary;
  final Key? key;
}

/// The app's one popup: the Figma popup style (title and close button at the
/// top, the message, then the standard buttons). Use it in place of
/// `AlertDialog`: a lone "OK" is one primary action; a question is an
/// outlined [MovezoDialogAction] beside a primary one.
///
/// Resolves to the pressed action's value, or null when closed or dismissed.
/// With [dismissible] false there is no close button, back does nothing and
/// the driver must press an action.
Future<T?> showMovezoDialog<T>(
  BuildContext context, {
  required String title,
  String? message,
  Widget? content,
  required List<MovezoDialogAction<T>> actions,
  bool dismissible = true,
  Key? sheetKey,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  isDismissible: dismissible,
  enableDrag: dismissible,
  // The Figma popups have no drag handle (the app theme turns one on).
  showDragHandle: false,
  backgroundColor: colorSurface,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
  ),
  builder: (sheetContext) => PopScope(
    canPop: dismissible,
    child: _DialogSheet<T>(
      key: sheetKey,
      title: title,
      message: message,
      content: content,
      actions: actions,
      dismissible: dismissible,
    ),
  ),
);

class _DialogSheet<T> extends StatelessWidget {
  const _DialogSheet({
    super.key,
    required this.title,
    required this.message,
    required this.content,
    required this.actions,
    required this.dismissible,
  });

  final String title;
  final String? message;
  final Widget? content;
  final List<MovezoDialogAction<T>> actions;
  final bool dismissible;

  Widget _button(BuildContext context, MovezoDialogAction<T> action) =>
      action.primary
      ? MovezoPrimaryButton(
          key: action.key,
          label: action.label,
          icon: null,
          onPressed: () => Navigator.pop(context, action.value),
        )
      : SizedBox(
          height: DesignMetrics.controlHeight,
          child: OutlinedButton(
            key: action.key,
            onPressed: () => Navigator.pop(context, action.value),
            style: OutlinedButton.styleFrom(
              foregroundColor: colorregulartext,
              side: BorderSide(color: colorsecondary),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
              ),
            ),
            child: AppLocalizedText(
              action.label,
              style: TextStyle(
                fontFamily: Fonts.satoshiBold,
                fontSize: Fonts.sizeBold,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 25, 20, 25),
      child: Align(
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
                    child: AppLocalizedText(
                      title,
                      style: TextStyle(
                        fontFamily: Fonts.satoshiBold,
                        fontSize: Fonts.sizeBold,
                        fontWeight: FontWeight.w700,
                        color: colorregulartext,
                      ),
                    ),
                  ),
                  if (dismissible) ...[
                    const SizedBox(width: 12),
                    MovezoSheetCloseButton(onTap: () => Navigator.pop(context)),
                  ],
                ],
              ),
              const SizedBox(height: 20),
              if (message != null)
                AppLocalizedText(
                  message!,
                  style: TextStyle(
                    fontFamily: Fonts.satoshiRegular,
                    fontSize: Fonts.sizeRegular,
                    color: colorregulartext,
                  ),
                ),
              if (content != null) Flexible(child: content!),
              const SizedBox(height: 25),
              if (actions.length == 1)
                _button(context, actions.first)
              else
                Row(
                  children: [
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(child: _button(context, actions[i])),
                    ],
                  ],
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
