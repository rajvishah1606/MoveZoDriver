import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import '../../../core/constants/color_constant.dart';
import '../../../core/routes/app_navigator.dart';
import '../../../core/routes/app_pages.dart';
import '../widgets/driver_components.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';
import 'package:movezodriver/screens/settings/screens/help_support_screen.dart';

class DriverProfileScreen extends StatelessWidget {
  const DriverProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: colorbackground,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(25, 16, 25, 16),
          children: [
            AppLocalizedText(
              'profile'.tr(),
              style: TextStyle(
                fontSize: Fonts.sizeHeading,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            DriverSurfaceCard(
              child: Row(
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      color: themed(0xFFE7ECFF),
                      shape: BoxShape.circle,
                    ),
                    child: AppIcon(
                      CommonImages.User,
                      size: 34,
                      color: colorPrimary,
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppLocalizedText(
                          'Rajesh Kumar',
                          style: TextStyle(
                            fontSize: Fonts.sizeBold,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 3),
                        AppLocalizedText(
                          '+91 98765 43210',
                          style: TextStyle(
                            color: themed(0xFF777777),
                            fontSize: Fonts.sizeRegular,
                          ),
                        ),
                        SizedBox(height: 5),
                        AppLocalizedText(
                          'VERIFIED DRIVER',
                          style: TextStyle(
                            color: themed(0xFF4A9B58),
                            fontSize: Fonts.sizeBold,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AppIcon(CommonImages.pen, size: 19, color: colorPrimary),
                ],
              ),
            ),
            const SizedBox(height: 16),
            DriverSurfaceCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  DriverActionRow(
                    icon: Icons.badge_outlined,
                    title: 'driver_documents'.tr(),
                  ),
                  Divider(height: 1, indent: 42),
                  DriverActionRow(
                    icon: Icons.local_shipping_outlined,
                    title: 'vehicle_information'.tr(),
                  ),
                  Divider(height: 1, indent: 42),
                  DriverActionRow(
                    icon: Icons.account_balance_wallet_outlined,
                    title: 'bank_payment_details'.tr(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            DriverSurfaceCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  DriverActionRow(
                    icon: Icons.language_rounded,
                    title: 'language'.tr(),
                    onTap: () => AppNavigator.push(context, Routes.language),
                  ),
                  Divider(height: 1, indent: 42),
                  DriverActionRow(
                    icon: Icons.support_agent_rounded,
                    title: 'help_support'.tr(),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const HelpSupportScreen(),
                      ),
                    ),
                  ),
                  Divider(height: 1, indent: 42),
                  DriverActionRow(
                    icon: Icons.settings_outlined,
                    title: 'settings'.tr(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            DriverSurfaceCard(
              padding: EdgeInsets.zero,
              child: DriverActionRow(
                icon: Icons.logout_rounded,
                title: 'logout'.tr(),
                trailing: const SizedBox.shrink(),
                onTap: () {},
              ),
            ),
          ],
        ),
      ),
    );
  }
}
