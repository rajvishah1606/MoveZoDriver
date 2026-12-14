import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../data/referral_repository.dart';

/// Refer & Earn icons (Figma SVGs in assets/icons_svg).
class ReferralSvg extends StatelessWidget {
  const ReferralSvg(this.name, {super.key, this.size = 20});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) =>
      SvgPicture.asset('assets/icons_svg/$name.svg', width: size, height: size);
}

/// Light-blue rounded banner: two-line headline (black, then blue), a line
/// of copy, an optional action chip and an illustration on the right.
class ReferralHeroBanner extends StatelessWidget {
  const ReferralHeroBanner({
    super.key,
    required this.titleTop,
    required this.titleBottom,
    required this.body,
    required this.image,
    required this.height,
    required this.imageRect,
    this.action,
    this.onAction,
  });

  final String titleTop;
  final String titleBottom;
  final String body;

  /// assets/images path.
  final String image;
  final double height;

  /// The illustration's place (Figma: right / bottom offsets, size).
  final ({double right, double bottom, double width, double height}) imageRect;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: themed(0xFFF0F6FE),
      borderRadius: BorderRadius.circular(30),
    ),
    child: Stack(
      children: [
        Positioned(
          right: imageRect.right,
          bottom: imageRect.bottom,
          width: imageRect.width,
          height: imageRect.height,
          child: Image.asset(image, fit: BoxFit.cover),
        ),
        Positioned(
          left: 20,
          top: 0,
          bottom: 0,
          width: 191,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLocalizedText(
                titleTop.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeDisplay,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                  color: themed(0xFF010101),
                ),
              ),
              AppLocalizedText(
                titleBottom,
                translate: false,
                style: const TextStyle(
                  fontSize: Fonts.sizeDisplay,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                  color: Color(0xFF3F68FF),
                ),
              ),
              const SizedBox(height: 7),
              AppLocalizedText(
                body.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  height: 1.25,
                  color: themed(0xFF010101),
                ),
              ),
              if (action != null) ...[
                const SizedBox(height: 7),
                Material(
                  color: const Color(0xFF232322),
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    key: const ValueKey('refer-now'),
                    onTap: onAction,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 5,
                      ),
                      child: AppLocalizedText(
                        action!.tr(),
                        style: const TextStyle(
                          fontSize: Fonts.sizeCaption,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// White tile: an icon in a light-blue box, then a value and/or label.
class ReferralTile extends StatelessWidget {
  const ReferralTile({
    super.key,
    required this.icon,
    required this.label,
    this.value,
    this.onTap,
  });

  /// ReferralSvg name.
  final String icon;
  final String label;
  final String? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: colorSurface,
    borderRadius: BorderRadius.circular(10),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        height: 94,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(8.4),
                decoration: BoxDecoration(
                  color: themed(0xFFE8F2FD),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: ReferralSvg(icon, size: 25),
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (value != null) ...[
                      AppLocalizedText(
                        value!,
                        translate: false,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: Fonts.sizeBold,
                          fontWeight: FontWeight.w700,
                          color: themed(0xFF333333),
                        ),
                      ),
                      const SizedBox(height: 3),
                    ],
                    AppLocalizedText(
                      label.tr(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: value == null
                          ? TextStyle(
                              fontSize: Fonts.sizeRegular,
                              fontWeight: FontWeight.w700,
                              color: themed(0xFF333333),
                            )
                          : TextStyle(
                              fontSize: Fonts.sizeCaption,
                              fontWeight: FontWeight.w500,
                              color: themed(0xFF656565),
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// "Your Referral Code": the code with Copy, and Share Invite Link.
class ReferralCodeCard extends StatelessWidget {
  const ReferralCodeCard({super.key, required this.summary});
  final ReferralSummary summary;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 15),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppLocalizedText(
          'refer_your_code'.tr(),
          style: TextStyle(
            fontSize: Fonts.sizeRegular,
            fontWeight: FontWeight.w700,
            color: colorregulartext,
          ),
        ),
        const SizedBox(height: 15),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: BoxDecoration(
            color: themed(0xFFF1F7FD),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: themed(0xFFE1E1E1)),
          ),
          child: Row(
            children: [
              Expanded(
                child: AppLocalizedText(
                  summary.code.isEmpty ? '—' : summary.code,
                  key: const ValueKey('referral-code'),
                  translate: false,
                  style: TextStyle(
                    fontSize: Fonts.sizeHeading,
                    color: themed(0xFF010101),
                  ),
                ),
              ),
              InkResponse(
                key: const ValueKey('referral-copy-code'),
                radius: 20,
                onTap: () => ReferralShare.copy(context, summary.code),
                child: const ReferralSvg('copy'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 15),
        ReferralShareButton(summary: summary),
      ],
    ),
  );
}

/// Blue gradient "Share Invite Link" button (the system share sheet).
class ReferralShareButton extends StatelessWidget {
  const ReferralShareButton({super.key, required this.summary});
  final ReferralSummary summary;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: primaryGradient,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        key: const ValueKey('referral-share'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => ReferralShare.share(context, summary),
        child: SizedBox(
          height: 45,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const ReferralSvg('share_white'),
              const SizedBox(width: 7),
              AppLocalizedText(
                'refer_share_invite_link'.tr(),
                style: const TextStyle(
                  fontSize: Fonts.sizeTitle,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Sharing the invite: the message, copy, share sheet, WhatsApp, Telegram.
abstract final class ReferralShare {
  /// "Join Movezo … code JAYE123 …", with the link when there is one.
  static String message(ReferralSummary summary) => summary.inviteLink.isEmpty
      ? 'refer_share_message'.tr(args: [summary.code])
      : 'refer_share_message_link'.tr(args: [summary.code, summary.inviteLink]);

  /// False (with a message) when there is no code to share yet.
  static bool _hasCode(BuildContext context, String code) {
    if (code.isNotEmpty) return true;
    _toast(context, 'refer_no_code');
    return false;
  }

  static void _toast(BuildContext context, String key) =>
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: AppLocalizedText(key.tr()),
            behavior: SnackBarBehavior.floating,
          ),
        );

  static Future<void> copy(BuildContext context, String text) async {
    if (!_hasCode(context, text)) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) _toast(context, 'refer_copied');
  }

  static Future<void> share(
    BuildContext context,
    ReferralSummary summary,
  ) async {
    if (!_hasCode(context, summary.code)) return;
    await SharePlus.instance.share(ShareParams(text: message(summary)));
  }

  /// Opens [app], else [web], else the share sheet.
  static Future<void> _open(
    BuildContext context,
    ReferralSummary summary,
    Uri app,
    Uri web,
  ) async {
    if (!_hasCode(context, summary.code)) return;
    for (final uri in [app, web]) {
      if (await canLaunchUrl(uri) &&
          await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        return;
      }
    }
    if (context.mounted) await share(context, summary);
  }

  static Future<void> whatsApp(BuildContext context, ReferralSummary summary) {
    final text = Uri.encodeComponent(message(summary));
    return _open(
      context,
      summary,
      Uri.parse('whatsapp://send?text=$text'),
      Uri.parse('https://wa.me/?text=$text'),
    );
  }

  static Future<void> telegram(BuildContext context, ReferralSummary summary) {
    final text = Uri.encodeComponent(message(summary));
    final url = Uri.encodeComponent(summary.inviteLink);
    return _open(
      context,
      summary,
      Uri.parse('tg://msg?text=$text'),
      Uri.parse('https://t.me/share/url?url=$url&text=$text'),
    );
  }
}
