import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/routes/app_navigator.dart';
import '../../../core/services/shared_preferences.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../login/screens/login_screen.dart';

/// Shown once, before the Login screen: the driver picks the app language.
class LanguageSelectScreen extends StatefulWidget {
  const LanguageSelectScreen({super.key});

  @override
  State<LanguageSelectScreen> createState() => _LanguageSelectScreenState();
}

class _LanguageSelectScreenState extends State<LanguageSelectScreen> {
  static const _languages = <(String code, String labelKey, String flag)>[
    ('en', 'lang_en', '🇬🇧'),
    ('hi', 'lang_hi', '🇮🇳'),
    ('gu', 'lang_gu', '🇮🇳'),
  ];

  bool _busy = false;

  Future<void> _select(String code) async {
    if (_busy || context.locale.languageCode == code) return;
    setState(() => _busy = true);
    try {
      await context.setLocale(Locale(code));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _continue() async {
    if (_busy) return;
    setState(() => _busy = true);
    await AppPreferences.setLanguageCode(context.locale.languageCode);
    if (!mounted) return;
    AppNavigator.pushReplacementRoute(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = context.locale.languageCode;
    return Scaffold(
      backgroundColor: colorbackground,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(25, 40, 25, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLocalizedText(
                'language_title'.tr(),
                translate: false,
                style: TextStyle(
                  fontFamily: Fonts.satoshiBold,
                  fontSize: Fonts.sizeDisplay,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
              const SizedBox(height: 6),
              AppLocalizedText(
                'choose_language_subtitle'.tr(),
                translate: false,
                style: TextStyle(
                  fontFamily: Fonts.satoshiRegular,
                  fontSize: Fonts.sizeRegular,
                  color: colorRegularSubText,
                ),
              ),
              const SizedBox(height: 30),
              for (final (code, labelKey, flag) in _languages) ...[
                _LanguageTile(
                  flag: flag,
                  label: labelKey.tr(),
                  selected: code == selected,
                  onTap: () => _select(code),
                ),
                const SizedBox(height: 12),
              ],
              const Spacer(),
              MovezoPrimaryButton(
                label: 'continue'.tr(),
                onPressed: _busy ? null : _continue,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LanguageTile extends StatelessWidget {
  const _LanguageTile({
    required this.flag,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String flag;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(10),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: selected ? colorsecondary : colorAppBarButtonBorder,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          Text(
            flag,
            style: const TextStyle(fontSize: Fonts.sizeDisplay, height: 1),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: AppLocalizedText(
              label,
              translate: false,
              style: TextStyle(
                fontFamily: Fonts.satoshiRegular,
                fontSize: Fonts.sizeRegular,
                color: colorregulartext,
              ),
            ),
          ),
          if (selected) Icon(Icons.check_circle_rounded, color: colorsecondary),
        ],
      ),
    ),
  );
}
