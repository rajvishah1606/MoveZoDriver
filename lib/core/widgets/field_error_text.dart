import 'package:flutter/material.dart';

import '../constants/color_constant.dart';
import '../constants/common_font.dart';
import 'app_localized_text.dart';

/// The error line shown below a field. [message] is already translated.
class FieldErrorText extends StatelessWidget {
  const FieldErrorText(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(4, 5, 4, 0),
      child: AppLocalizedText(
        message,
        style: TextStyle(
          color: error,
          fontFamily: Fonts.satoshiRegular,
          fontSize: Fonts.sizeRegular,
          height: 1.2,
        ),
      ),
    ),
  );
}
