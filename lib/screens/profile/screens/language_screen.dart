import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/services/shared_preferences.dart';
import '../widgets/profile_components.dart';

class LanguageScreen extends StatefulWidget {
  const LanguageScreen({super.key});

  @override
  State<LanguageScreen> createState() => _LanguageScreenState();
}

class _LanguageScreenState extends State<LanguageScreen> {
  static const _languages = <_LanguageOption>[
    _LanguageOption(code: 'en', labelKey: 'lang_en', flag: '🇬🇧'),
    _LanguageOption(code: 'hi', labelKey: 'lang_hi', flag: '🇮🇳'),
    _LanguageOption(code: 'gu', labelKey: 'lang_gu', flag: '🇮🇳'),
  ];

  bool _isChanging = false;

  Future<void> _selectLanguage(_LanguageOption language) async {
    if (_isChanging || context.locale.languageCode == language.code) return;
    setState(() => _isChanging = true);
    try {
      await AppPreferences.setLanguageCode(language.code);
      if (!mounted) return;
      await context.setLocale(Locale(language.code));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            // Translated when drawn: the new language's text may still
            // be loading at this point.
            content: Builder(
              builder: (context) {
                // Redraws once the new language is in.
                Localizations.localeOf(context);
                return AppLocalizedText(
                  'language_changed'.tr(),
                  translate: false,
                );
              },
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } finally {
      if (mounted) setState(() => _isChanging = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedCode = context.locale.languageCode;
    return Scaffold(
      backgroundColor: colorbackground,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(25, 12, 25, 24),
          children: [
            ProfilePageHeader(
              title: 'language_title'.tr(),
              subtitle: 'choose_language_subtitle'.tr(),
            ),
            const SizedBox(height: 34),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _languages.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 1.3,
              ),
              itemBuilder: (context, index) {
                final language = _languages[index];
                return _LanguageCard(
                  language: language,
                  selected: language.code == selectedCode,
                  enabled: !_isChanging,
                  onTap: () => _selectLanguage(language),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _LanguageCard extends StatelessWidget {
  const _LanguageCard({
    required this.language,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final _LanguageOption language;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: colorSurface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? colorsecondary : colorAppBarButtonBorder,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppLocalizedText(
                    language.flag,
                    style: const TextStyle(fontSize: 43, height: 1),
                  ),
                  const SizedBox(height: 14),
                  AppLocalizedText(
                    language.labelKey.tr(),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: Fonts.satoshiRegular,
                      fontSize: Fonts.sizeRegular,
                      color: colorregulartext,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              Positioned(
                right: -1,
                top: -1,
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: colorsecondary,
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x26000000),
                        blurRadius: 5,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _LanguageOption {
  const _LanguageOption({
    required this.code,
    required this.labelKey,
    required this.flag,
  });

  final String code;
  final String labelKey;
  final String flag;
}
