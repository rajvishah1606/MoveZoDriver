import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';

import '../utlis/ui_text_keys.dart';

/// Localizes app-owned copy at display time, leaving unknown/dynamic data intact.
/// Keeping the original copy also lets a mounted page react to locale changes.
class AppLocalizedText extends StatelessWidget {
  const AppLocalizedText(
    this.data, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.selectionColor,
    this.translate = true,
  });

  final String data;
  final TextStyle? style;
  final StrutStyle? strutStyle;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final Locale? locale;
  final bool? softWrap;
  final TextOverflow? overflow;
  final TextScaler? textScaler;
  final int? maxLines;
  final String? semanticsLabel;
  final TextWidthBasis? textWidthBasis;
  final TextHeightBehavior? textHeightBehavior;
  final Color? selectionColor;

  /// False for customer-entered names, addresses, messages, and other raw data.
  final bool translate;

  @override
  Widget build(BuildContext context) => Text(
    translate ? localizeUiText(data, context) : data,
    style: style,
    strutStyle: strutStyle,
    textAlign: textAlign,
    textDirection: textDirection,
    locale: locale,
    softWrap: softWrap,
    overflow: overflow,
    textScaler: textScaler,
    maxLines: maxLines,
    semanticsLabel: semanticsLabel == null
        ? null
        : localizeUiText(semanticsLabel!, context),
    textWidthBasis: textWidthBasis,
    textHeightBehavior: textHeightBehavior,
    selectionColor: selectionColor,
  );
}

String localizeUiText(String text, BuildContext context) {
  if (EasyLocalization.of(context) == null) return text;
  final patterns = <String, String>{
    r'^(\d{2}:\d{2}) Mins$': 'ui_minutes_value',
    r'^(\d+) min$': 'ui_travel_minutes',
    r'^(.+) • Up to (.+)$': 'ui_vehicle_capacity_value',
    r'^Up to (.+)$': 'ui_capacity_value',
    r'^Loader (\d+)$': 'ui_loader_number',
    r'^Crew member (\d+)$': 'ui_crew_member_number',
    r'^Swipe to (.+)$': 'ui_swipe_action',
    r'^(.+): renewal reminder$': 'ui_renewal_reminder',
  };
  for (final entry in patterns.entries) {
    final match = RegExp(entry.key).firstMatch(text);
    if (match != null) {
      return tr(
        entry.value,
        context: context,
        args: [
          for (var i = 1; i <= match.groupCount; i++)
            localizeUiText(match.group(i)!, context),
        ],
      );
    }
  }
  final key =
      uiTextKeys[text] ?? (uiTextKeys.values.contains(text) ? text : null);
  if (key == null) return text;
  final translated = tr(key, context: context);
  return translated == key ? text : translated;
}
