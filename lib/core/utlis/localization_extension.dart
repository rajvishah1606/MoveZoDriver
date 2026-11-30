import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

extension AppLocalizationExtension on String {
  /// Translates standard English digit characters into target localized scripts (Hindi/Gujarati)
  String localizeDigits(BuildContext context) {
    const english = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
    const hindi = ['०', '१', '२', '३', '४', '५', '६', '७', '८', '९'];
    const gujarati = ['૦', '૧', '૨', '૩', '૪', '૫', '૬', '૭', '૮', '૯'];

    final language = context.locale.languageCode;
    final digits = language == 'hi'
        ? hindi
        : language == 'gu'
        ? gujarati
        : english;

    String currentText = this;
    for (int i = 0; i < 10; i++) {
      currentText = currentText.replaceAll(english[i], digits[i]);
    }

    return currentText;
  }
}
