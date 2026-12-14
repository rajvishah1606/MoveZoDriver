import 'field_error_text.dart';
import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants/color_constant.dart';
import '../constants/common_font.dart';
import '../constants/design_metrics.dart';
import 'movezo_field_decoration.dart';

class MovezoMobileNumberField extends StatelessWidget {
  const MovezoMobileNumberField({
    super.key,
    required this.controller,
    this.label = 'phone',
    this.hasError = false,
    this.errorText,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final bool hasError;

  /// Shown below the field; also turns the borders red.
  final String? errorText;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final invalid = hasError || errorText != null;
    final row = Row(
      children: [
        Container(
          height: DesignMetrics.fieldHeight,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: colorSurface,
            borderRadius: BorderRadius.circular(DesignMetrics.fieldRadius),
            border: Border.all(
              color: invalid ? Colors.red : colorAppBarButtonBorder,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppLocalizedText(
                '🇮🇳',
                style: TextStyle(fontSize: Fonts.sizeTitle),
              ),
              SizedBox(width: 7),
              AppLocalizedText(
                '+91',
                style: TextStyle(
                  fontFamily: Fonts.satoshiMedium,
                  fontSize: Fonts.sizeRegular,
                  fontWeight: FontWeight.w500,
                  color: colorregulartext,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 15),
        Expanded(
          child: Container(
            height: DesignMetrics.fieldHeight,
            decoration: BoxDecoration(
              color: colorSurface,
              borderRadius: BorderRadius.circular(DesignMetrics.fieldRadius),
              border: Border.all(
                color: invalid ? Colors.red : colorAppBarButtonBorder,
              ),
            ),
            child: TextFormField(
              controller: controller,
              keyboardType: TextInputType.phone,
              maxLength: 10,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(10),
              ],
              onChanged: onChanged,
              textAlignVertical: TextAlignVertical.center,
              style: TextStyle(
                fontFamily: Fonts.satoshiRegular,
                fontSize: Fonts.sizeRegular,
                color: colorregulartext,
              ),
              decoration: MovezoFieldDecoration.build(
                label: label.tr(),
                counterText: '',
              ),
            ),
          ),
        ),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [row, if (errorText != null) FieldErrorText(errorText!)],
    );
  }
}
