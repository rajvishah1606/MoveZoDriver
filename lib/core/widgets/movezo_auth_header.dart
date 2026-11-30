import 'package:flutter/material.dart';

import '../constants/app_text_styles.dart';
import 'app_localized_text.dart';
import 'movezo_logo.dart';

/// Logo, title and subtitle shared by the auth and KYC screens.
///
/// The space above and below the logo comes from [MovezoLogoSection] so every
/// logo screen (login, signup, OTP, KYC...) lines up the same way. The header
/// expects to sit at the top of a [SafeArea].
class MovezoAuthHeader extends StatelessWidget {
  const MovezoAuthHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.subtitleMaxLines = 1,
  });

  final String title;
  final String subtitle;
  final int subtitleMaxLines;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Sign-in screens show the Partner logo; only the splash shows the
        // MoveZo logo.
        const MovezoLogoSection(partner: true),
        AppLocalizedText(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.pageTitle,
        ),
        const SizedBox(height: 5),
        // Reserves every subtitle line so the form below keeps its position
        // when a translation is shorter.
        SizedBox(
          height: 18.0 * subtitleMaxLines,
          child: AppLocalizedText(
            subtitle,
            maxLines: subtitleMaxLines,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.regular.copyWith(height: 1.5),
          ),
        ),
      ],
    );
  }
}
