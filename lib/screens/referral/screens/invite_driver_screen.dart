import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../provider/referral_provider.dart';
import '../widgets/referral_components.dart';

/// Invite a Driver (Figma 3841:10948): banner, referral code with Share,
/// share options (Copy Link, WhatsApp, Telegram, More), more-rewards banner
/// and the referral terms. Opened from Refer & Earn ("Refer Now").
class InviteDriverScreen extends StatelessWidget {
  const InviteDriverScreen({super.key});

  static const _terms = [
    'refer_term_verification',
    'refer_term_shipments',
    'refer_term_self',
    'refer_term_credit',
  ];

  @override
  Widget build(BuildContext context) {
    final summary = context.watch<ReferralProvider>().summary;
    // Copy Link copies the invite link, or the whole message without one.
    final linkToCopy = summary.inviteLink.isNotEmpty
        ? summary.inviteLink
        : summary.code.isEmpty
        ? ''
        : ReferralShare.message(summary);
    return Scaffold(
      backgroundColor: colorbackground,
      appBar: const CommonAppBar(
        title: 'refer_invite_title',
        subtitle: 'refer_earn_subtitle',
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(25, 16, 25, 28),
        children: [
          ReferralHeroBanner(
            titleTop: 'refer_invite_hero_top',
            titleBottom: 'refer_invite_hero_bottom'.tr(),
            body: 'refer_invite_hero_body',
            image: 'assets/images/refer_invite_hero.png',
            height: 185,
            imageRect: (right: 0, bottom: 8, width: 157, height: 143),
          ),
          const SizedBox(height: 24),
          ReferralCodeCard(summary: summary),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: ReferralTile(
                  key: const ValueKey('refer-copy-link'),
                  icon: 'link',
                  label: 'refer_copy_link',
                  onTap: () => ReferralShare.copy(context, linkToCopy),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ReferralTile(
                  key: const ValueKey('refer-whatsapp'),
                  icon: 'whatsapp',
                  label: 'refer_whatsapp',
                  onTap: () => ReferralShare.whatsApp(context, summary),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ReferralTile(
                  key: const ValueKey('refer-telegram'),
                  icon: 'telegram',
                  label: 'refer_telegram',
                  onTap: () => ReferralShare.telegram(context, summary),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ReferralTile(
                  key: const ValueKey('refer-more'),
                  icon: 'menu_dots',
                  label: 'refer_more',
                  onTap: () => ReferralShare.share(context, summary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          ReferralHeroBanner(
            titleTop: 'refer_more_top',
            titleBottom: 'refer_more_bottom'.tr(),
            body: 'refer_more_body',
            image: 'assets/images/refer_more_rewards.png',
            height: 149,
            imageRect: (right: 2, bottom: 10, width: 140, height: 128),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: themed(0xFFF0F6FE),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Blue gradient title, as in the design.
                ShaderMask(
                  shaderCallback: primaryGradient.createShader,
                  child: AppLocalizedText(
                    'refer_terms_title'.tr(),
                    style: const TextStyle(
                      fontSize: Fonts.sizeRegular,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                for (final term in _terms)
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 2),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppLocalizedText(
                          '•  ',
                          translate: false,
                          style: TextStyle(
                            fontSize: Fonts.sizeCaption,
                            color: themed(0xFF333333),
                          ),
                        ),
                        Expanded(
                          child: AppLocalizedText(
                            term.tr(),
                            style: TextStyle(
                              fontSize: Fonts.sizeCaption,
                              fontWeight: FontWeight.w500,
                              color: themed(0xFF333333),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
