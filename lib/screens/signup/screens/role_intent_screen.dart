import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:movezodriver/core/constants/common_images.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/routes/app_navigator.dart';
import '../../../core/routes/app_pages.dart';
import '../../../core/widgets/movezo_auth_header.dart';
import '../../../core/widgets/movezo_info_sheet.dart';
import '../../../core/widgets/movezo_primary_button.dart';

class RoleIntentScreen extends StatefulWidget {
  const RoleIntentScreen({super.key});

  @override
  State<RoleIntentScreen> createState() => _RoleIntentScreenState();
}

class _RoleIntentScreenState extends State<RoleIntentScreen> {
  int? _selection;

  void _continue() {
    if (_selection == null) return;
    if (_selection == 1 || _selection == 2) {
      // DP-25 has no route or invite API in this project. Never register an
      // invited team member through the individual driver endpoint.
      showMovezoInfoSheet(
        context,
        image: _selection == 2
            ? CommonImages.inviteCode
            : CommonImages.business,
        // The fleet icon is a small 40px asset: shown at its own size.
        imageSize: _selection == 2 ? 100 : 48,
        title: _selection == 2 ? 'role_team_title' : 'role_fleet_title',
        message: _selection == 2
            ? 'role_team_setup_required'
            : 'role_fleet_setup_required',
      );
      return;
    }
    AppNavigator.push(
      context,
      Routes.signupDetails,
      arguments: {
        'partnerRole': _selection == 1 ? 'fleet' : 'individual',
        'isBusiness': _selection == 1,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: colorbackground,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(25, 0, 25, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MovezoAuthHeader(
                title: 'role_intent'.tr(),
                subtitle: 'choose_work_type'.tr(),
              ),
              const SizedBox(height: 15),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: colorSurface,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    _option(
                      0,
                      'want_to_drive'.tr(),
                      'drive_subtitle'.tr(),
                      CommonImages.driver,
                    ),
                    const SizedBox(height: 10),
                    _option(
                      1,
                      'role_fleet_title'.tr(),
                      'role_fleet_subtitle'.tr(),
                      CommonImages.business,
                    ),
                    const SizedBox(height: 10),
                    _option(
                      2,
                      'have_invite_code'.tr(),
                      'role_invite_subtitle'.tr(),
                      CommonImages.inviteCode,
                    ),
                    const SizedBox(height: 15),
                    MovezoPrimaryButton(
                      label: 'next'.tr(),
                      onPressed: _selection == null ? null : _continue,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _option(int index, String title, String subtitle, String icon) {
    final selected = _selection == index;
    return Semantics(
      key: ValueKey('partner-role-$index'),
      checked: selected,
      inMutuallyExclusiveGroup: true,
      child: InkWell(
        onTap: () => setState(() => _selection = index),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: const BoxConstraints(minHeight: 96),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          decoration: BoxDecoration(
            color: selected ? vehicleSelectedCardColor : themed(0xFFF8F8F8),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? colorsecondary : themed(0xFFEEEEEE),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 48,
                height: 41,
                child: Image.asset(icon, fit: BoxFit.contain),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AppLocalizedText(
                      title,
                      style: TextStyle(
                        fontSize: Fonts.sizeBold,
                        color: colorregulartext,
                        fontWeight: FontWeight.w700,
                        fontFamily: Fonts.satoshiBold,
                        height: 1.2,
                      ),
                    ),
                    AppLocalizedText(
                      subtitle,
                      style: TextStyle(
                        color: colorRegularSubText,
                        fontFamily: Fonts.satoshiRegular,
                        fontSize: Fonts.sizeRegular,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: 22,
                color: selected ? colorsecondary : colorRegularSubText,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
