import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import '../../../core/utils/phone_number_utils.dart';
import '../../../core/utlis/input_validators.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/design_metrics.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/movezo_mobile_number_field.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../kyc/widgets/kyc_form_components.dart';
import '../models/team_member.dart';

/// What the invite sheet collects.
typedef MemberInvite = ({String name, String phone, TeamMemberRole role});

/// Bottom sheet that collects a team invite; pops a [MemberInvite], or null
/// when dismissed.
Future<MemberInvite?> showInviteMemberSheet(BuildContext context) =>
    showModalBottomSheet<MemberInvite>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: colorSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => const _InviteForm(),
    );

class _InviteForm extends StatefulWidget {
  const _InviteForm();

  @override
  State<_InviteForm> createState() => _InviteFormState();
}

class _InviteFormState extends State<_InviteForm> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  TeamMemberRole _role = TeamMemberRole.loader;
  bool _showErrors = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _submit() {
    setState(() => _showErrors = true);
    if (!InputValidators.isValidPersonName(_name.text, max: 50) ||
        !PhoneNumberUtils.isValidIndianMobile(_phone.text))
      return;
    Navigator.pop(context, (
      name: _name.text.trim(),
      phone: _phone.text.trim(),
      role: _role,
    ));
  }

  @override
  Widget build(BuildContext context) => Padding(
    // Lifts the sheet above the keyboard.
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppLocalizedText(
            'invite_member'.tr(),
            style: TextStyle(
              fontFamily: Fonts.satoshiBold,
              fontSize: Fonts.sizeBold + 2,
              fontWeight: FontWeight.w700,
              color: colorregulartext,
            ),
          ),
          const SizedBox(height: 14),
          KycTextField(
            label: 'member_name',
            controller: _name,
            onChanged: (_) => setState(() {}),
            textCapitalization: TextCapitalization.words,
            errorText:
                _showErrors &&
                    !InputValidators.isValidPersonName(_name.text, max: 50)
                ? 'field_required'.tr()
                : null,
          ),
          const SizedBox(height: 12),
          MovezoMobileNumberField(
            controller: _phone,
            errorText:
                _showErrors &&
                    !PhoneNumberUtils.isValidIndianMobile(_phone.text)
                ? 'invalid_phone'.tr()
                : null,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            children: [
              for (final role in TeamMemberRole.values)
                ChoiceChip(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      DesignMetrics.buttonRadius,
                    ),
                  ),
                  label: AppLocalizedText('role_${role.name}'.tr()),
                  selected: _role == role,
                  onSelected: (_) => setState(() => _role = role),
                ),
            ],
          ),
          const SizedBox(height: 18),
          MovezoPrimaryButton(label: 'send_invite'.tr(), onPressed: _submit),
        ],
      ),
    ),
  );
}
