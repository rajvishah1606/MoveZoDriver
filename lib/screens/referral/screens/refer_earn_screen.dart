import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../profile/provider/profile_provider.dart';
import '../data/referral_repository.dart';
import '../provider/referral_provider.dart';
import '../widgets/referral_components.dart';
import 'invite_driver_screen.dart';

/// Refer & Earn (Figma "My Wallet / Withdraw Money" 3812:12267): banner,
/// stats, referral code with Share, and how it works.
class ReferEarnScreen extends StatelessWidget {
  const ReferEarnScreen({super.key, this.repository});

  /// Where the referral data comes from (tests pass a stub).
  final ReferralRepository? repository;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) {
      final provider = ReferralProvider(repository: repository);
      provider.load(profileCode: _profileCode(context));
      return provider;
    },
    child: const _ReferEarnView(),
  );

  /// The profile's `referralCode`, when the profile is loaded.
  static String _profileCode(BuildContext context) {
    try {
      final code = context.read<ProfileProvider>().user['referralCode'];
      final text = code?.toString().trim() ?? '';
      return text == 'null' ? '' : text;
    } on ProviderNotFoundException {
      return '';
    }
  }
}

class _ReferEarnView extends StatelessWidget {
  const _ReferEarnView();

  static const _steps = [
    ('refer_step1_title', 'refer_step1_body'),
    ('refer_step2_title', 'refer_step2_body'),
    ('refer_step3_title', 'refer_step3_body'),
    ('refer_step4_title', 'refer_step4_body'),
  ];

  void _openInvite(BuildContext context) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ChangeNotifierProvider.value(
        value: context.read<ReferralProvider>(),
        child: const InviteDriverScreen(),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final referral = context.watch<ReferralProvider>();
    final summary = referral.summary;
    return Scaffold(
      backgroundColor: colorbackground,
      appBar: const CommonAppBar(
        title: 'refer_earn',
        subtitle: 'refer_earn_subtitle',
      ),
      body: RefreshIndicator(
        onRefresh: () =>
            referral.load(profileCode: ReferEarnScreen._profileCode(context)),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(25, 16, 25, 28),
          children: [
            ReferralHeroBanner(
              titleTop: 'refer_hero_top',
              titleBottom: 'refer_hero_bottom'.tr(),
              body: 'refer_hero_body',
              image: 'assets/images/refer_earn_hero.png',
              height: 185,
              imageRect: (right: -26, bottom: 2, width: 192, height: 175),
              action: 'refer_now',
              onAction: () => _openInvite(context),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: ReferralTile(
                    icon: 'refer_coin',
                    value:
                        '₹${NumberFormat.decimalPattern('en_IN').format(summary.totalRewardsEarned)}',
                    label: 'refer_total_earnings',
                  ),
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: ReferralTile(
                    icon: 'refer_user_check',
                    value: '${summary.successfulReferrals}',
                    label: 'refer_successful',
                  ),
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: ReferralTile(
                    icon: 'refer_hourglass',
                    value: '${summary.pendingRewards}',
                    label: 'refer_pending_rewards',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ReferralCodeCard(summary: summary),
            const SizedBox(height: 33),
            for (final (i, step) in _steps.indexed)
              _Step(
                number: i + 1,
                title: step.$1,
                body: step.$2,
                last: i == _steps.length - 1,
              ),
          ],
        ),
      ),
    );
  }
}

/// A "how it works" step: numbered blue circle, title and line, with a
/// grey connector down to the next step.
class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.title,
    required this.body,
    required this.last,
  });
  final int number;
  final String title;
  final String body;
  final bool last;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 40,
          child: Column(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: primaryGradient,
                  shape: BoxShape.circle,
                ),
                child: AppLocalizedText(
                  '$number',
                  translate: false,
                  style: const TextStyle(
                    fontSize: Fonts.sizeHeading,
                    color: Colors.white,
                  ),
                ),
              ),
              if (!last)
                Expanded(
                  child: Container(
                    width: 1,
                    constraints: const BoxConstraints(minHeight: 37),
                    color: themed(0xFFD9D9D9),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: last ? 0 : 37),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.start,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                AppLocalizedText(
                  title.tr(),
                  style: TextStyle(
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
                const SizedBox(height: 3),
                AppLocalizedText(
                  body.tr(),
                  style: TextStyle(
                    fontSize: Fonts.sizeCaption,
                    color: colorRegularSubText,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
