import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../screens/settings/data/settings_api.dart';
import '../../screens/settings/screens/legal_document_screen.dart';
import '../constants/color_constant.dart';
import '../constants/common_font.dart';

/// A required consent checkbox whose underlined parts open the published
/// Terms & Conditions / Privacy Policy.
class LegalConsentCheckbox extends StatefulWidget {
  const LegalConsentCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.hasError = false,
    this.showTerms = true,
    this.showPrivacy = true,
    this.textKey = 'consent_terms_privacy',
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final bool hasError;

  /// Which documents the text links to.
  final bool showTerms;
  final bool showPrivacy;

  /// Translation key. `{terms}` and `{privacy}` mark the links.
  final String textKey;

  @override
  State<LegalConsentCheckbox> createState() => _LegalConsentCheckboxState();
}

class _LegalConsentCheckboxState extends State<LegalConsentCheckbox> {
  final _terms = TapGestureRecognizer();
  final _privacy = TapGestureRecognizer();

  @override
  void initState() {
    super.initState();
    _terms.onTap = () =>
        _open('settings_terms', SettingsApi().termsAndConditions);
    _privacy.onTap = () =>
        _open('settings_privacy_policy', SettingsApi().privacyPolicy);
  }

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  void _open(String title, Future<LegalDocument?> Function() load) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LegalDocumentScreen(title: title, load: load),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final base = TextStyle(
      fontSize: Fonts.sizeRegular,
      color: widget.hasError && !widget.value
          ? const Color(0xFFC62828)
          : colorregulartext,
      fontFamily: Fonts.satoshiRegular,
    );
    final link = base.copyWith(
      color: colorsecondary,
      fontWeight: FontWeight.w700,
      decoration: TextDecoration.underline,
    );
    // "text {terms} text {privacy} text" -> spans.
    final spans = <InlineSpan>[];
    final pattern = RegExp(r'\{(terms|privacy)\}');
    final text = widget.textKey.tr();
    var last = 0;
    for (final match in pattern.allMatches(text)) {
      if (match.start > last) {
        spans.add(TextSpan(text: text.substring(last, match.start)));
      }
      final isTerms = match.group(1) == 'terms';
      spans.add(
        TextSpan(
          text: (isTerms ? 'terms_conditions' : 'settings_privacy_policy').tr(),
          style: link,
          recognizer: isTerms ? _terms : _privacy,
        ),
      );
      last = match.end;
    }
    if (last < text.length) spans.add(TextSpan(text: text.substring(last)));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 18,
          height: 18,
          child: Checkbox(
            key: const ValueKey('legal-consent-checkbox'),
            value: widget.value,
            activeColor: colorsecondary,
            side: widget.hasError && !widget.value
                ? const BorderSide(color: Color(0xFFC62828), width: 1.5)
                : null,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(3),
            ),
            onChanged: (v) => widget.onChanged(v ?? false),
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text.rich(TextSpan(style: base, children: spans)),
        ),
      ],
    );
  }
}
