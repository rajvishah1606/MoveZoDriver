import 'package:movezodriver/core/constants/launch_scope.dart';
import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:movezodriver/core/constants/common_images.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/movezo_confirm_sheet.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../../core/widgets/movezo_text_field.dart';
import '../../../core/routes/app_navigator.dart';
import '../../../core/routes/app_pages.dart';
import '../../kyc/provider/business_details_provider.dart';
import '../provider/profile_provider.dart';
import '../../driver/provider/driver_home_provider.dart';
import '../../driver/job_lock.dart';
import '../widgets/profile_components.dart';
import '../../saved_addresses/provider/saved_addresses_provider.dart';
// import '../../team/provider/team_provider.dart';
import '../../vehicle/screens/vehicle_list_screen.dart';
import '../../payout/screens/payout_account_screen.dart';
import '../../settings/screens/settings_screen.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/screens/settings/screens/help_support_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  /// The installed app's version, for the Logout row.
  String _version = '';

  @override
  void initState() {
    super.initState();
    appVersionLabel()
        .then((value) {
          if (mounted) setState(() => _version = value);
        })
        .catchError((_) {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ProfileProvider>().load();
      // For the count shown on the Saved Addresses row.
      // context.read<TeamProvider>().load();
      context.read<SavedAddressesProvider>().load();
    });
  }

  Future<void> _logout(ProfileProvider provider) async {
    if (JobLock.blocks(context)) return;
    final confirmed = await showMovezoConfirmSheet(
      context,
      title: 'logout_title',
      subtitle: 'logout_subtitle',
      message: 'logout_message',
      confirmLabel: 'logout',
    );
    if (!confirmed || !mounted) return;
    // Stop always-on location (and its notification) before the session
    // is cleared.
    await context.read<DriverHomeProvider>().goOfflineLocally();
    if (!mounted) return;
    await provider.logout();
    if (!mounted) return;
    AppNavigator.pushAndRemoveUntil(context, Routes.login);
  }

  /// Business Details, then the GSTIN as saved there.
  Future<void> _openBusinessDetails(ProfileProvider profile) async {
    await AppNavigator.push(context, Routes.businessDetails);
    if (mounted) await profile.loadBusiness();
  }

  Future<void> _showAddGstin(ProfileProvider provider) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x990D1B2A),
      builder: (_) => _AddGstinSheet(provider: provider),
    );
    if (!mounted || saved != true) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: AppLocalizedText('gstin_verified_saved'.tr()),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileProvider>();
    // final teamCount = context.watch<TeamProvider>().count;
    final addressCount = context.watch<SavedAddressesProvider>().count;
    return Scaffold(
      backgroundColor: colorbackground,
      body: SafeArea(
        child: profile.isLoading && profile.user.isEmpty
            ? Center(child: CircularProgressIndicator(color: colorsecondary))
            : ListView(
                padding: const EdgeInsets.fromLTRB(25, 12, 25, 22),
                children: [
                  Center(
                    child: Column(
                      children: [
                        AppLocalizedText(
                          'profile_business'.tr(),
                          style: TextStyle(
                            fontFamily: Fonts.satoshiBold,
                            fontSize: Fonts.sizeBold,
                            color: colorregulartext,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        AppLocalizedText(
                          'profile_subtitle'.tr(),
                          style: TextStyle(
                            fontFamily: Fonts.satoshiRegular,
                            fontSize: Fonts.sizeRegular,
                            color: colorRegularSubText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  ProfileMenuCard(
                    padding: EdgeInsets.zero,
                    children: [
                      InkWell(
                        onTap: () =>
                            AppNavigator.push(context, Routes.myProfile),
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 11,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                clipBehavior: Clip.antiAlias,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: themed(0xFFE8ECF7),
                                ),
                                child: profile.profileImageUrl.isEmpty
                                    ? AppIcon(
                                        CommonImages.User,
                                        size: 29,
                                        color: colorsecondary,
                                      )
                                    : Image.network(
                                        profile.profileImageUrl,
                                        headers: profile.imageHeaders,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) => AppIcon(
                                          CommonImages.User,
                                          size: 29,
                                          color: colorsecondary,
                                        ),
                                      ),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: AppLocalizedText(
                                            profile.displayName.isEmpty
                                                ? 'profile'.tr()
                                                : profile.displayName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: Fonts.satoshiBold,
                                              fontWeight: FontWeight.w700,
                                              fontSize: Fonts.sizeRegular + 1,
                                              color: colorregulartext,
                                            ),
                                          ),
                                        ),
                                        // Green "Verified" once all 3 KYC
                                        // documents are verified.
                                        if (profile
                                            .allKycDocumentsVerified) ...[
                                          const SizedBox(width: 5),
                                          const ProfileVerifiedBadge(
                                            compact: true,
                                          ),
                                        ],
                                      ],
                                    ),
                                    if (profile.email.isNotEmpty)
                                      AppLocalizedText(
                                        profile.email,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w500,
                                          fontFamily: Fonts.satoshiRegular,
                                          fontSize: 8.5,
                                          color: colorRegularSubText,
                                        ),
                                      ),
                                    if (profile.phone.isNotEmpty)
                                      AppLocalizedText(
                                        profile.phone,
                                        style: TextStyle(
                                          fontFamily: Fonts.satoshiRegular,
                                          fontWeight: FontWeight.w500,
                                          fontSize: 8.5,
                                          color: colorRegularSubText,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              AppIcon(
                                CommonImages.Arrow_right,
                                size: 20,
                                color: colorregulartext,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  ProfileSectionTitle('business_info'.tr()),
                  ProfileMenuCard(
                    children: [
                      ProfileMenuRow(
                        icon: CommonImages.Document,
                        title: 'gstin'.tr(),
                        subtitle: profile.hasGstin ? profile.gstin : null,
                        trailing: profile.isGstinVerified
                            ? const ProfileVerifiedBadge()
                            : profile.hasGstin
                            ? null
                            : _AddGstinButton(
                                onPressed: () => _showAddGstin(profile),
                              ),
                        // The design shows the verified badge without an arrow.
                        showChevron: !profile.isGstinVerified,
                        onTap: profile.hasGstin
                            ? () => _openBusinessDetails(profile)
                            : () => _showAddGstin(profile),
                      ),
                      ProfileMenuRow(
                        icon: CommonImages.business,
                        title: 'business_details'.tr(),
                        subtitle: profile.businessName.isEmpty
                            ? 'business_name'.tr()
                            : profile.businessName,
                        onTap: () => _openBusinessDetails(profile),
                      ),
                      ProfileMenuRow(
                        icon: CommonImages.bank_Details,
                        title: 'bank_details'.tr(),
                        subtitle: 'manage_bank_details'.tr(),
                        onTap: () async {
                          if (JobLock.blocks(context)) return;
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const PayoutAccountScreen(),
                            ),
                          );
                          if (mounted) await profile.loadMenuCounts();
                        },
                      ),
                      ProfileMenuRow(
                        icon: CommonImages.vehicle_Details,
                        title: 'vehicle_details'.tr(),
                        subtitle: 'vehicle_information'.tr(),
                        // Vehicle count only; expiry reminders (e.g.
                        // "Insurance expires in 25 days") aren't shown here.
                        trailingText: profile.vehicleCount == null
                            ? null
                            : '${profile.vehicleCount} Vehicles',
                        // Last row while Team Members is hidden.
                        showDivider: false,
                        onTap: () async {
                          if (JobLock.blocks(context)) return;
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const VehicleListScreen(),
                            ),
                          );
                          if (mounted) await profile.loadMenuCounts();
                        },
                      ),
                      // Team Members is hidden for now.
                      // ProfileMenuRow(
                      //   icon: CommonImages.members,
                      //   title: 'team_members'.tr(),
                      //   subtitle: 'team_subtitle'.tr(),
                      //   trailingText: teamCount == null
                      //       ? null
                      //       : 'members_count'.tr(args: ['$teamCount']),
                      //   showDivider: false,
                      //   onTap: () =>
                      //       AppNavigator.push(context, Routes.teamMembers),
                      // ),
                    ],
                  ),
                  ProfileSectionTitle('preferences'.tr()),
                  ProfileMenuCard(
                    children: [
                      ProfileMenuRow(
                        icon: CommonImages.Language,
                        title: 'language'.tr(),
                        subtitle: 'lang_subtitle'.tr(),
                        // Each language in its own script, as on the
                        // language screen.
                        trailingText: switch (context.locale.languageCode) {
                          'hi' => 'हिन्दी',
                          'gu' => 'ગુજરાતી',
                          _ => 'English',
                        },
                        trailingTextColor: themed(0xFF8F8F95),
                        showDivider: LaunchScope.withdrawals,
                        onTap: () =>
                            AppNavigator.push(context, Routes.language),
                      ),
                      // Same screen as Bank details; payout wording is
                      // Phase 2 (LaunchScope).
                      if (LaunchScope.withdrawals)
                        ProfileMenuRow(
                          icon: CommonImages.Card,
                          title: 'payout_row_title'.tr(),
                          subtitle: 'payout_row_subtitle'.tr(),
                          trailingText: profile.paymentMethodCount == null
                              ? null
                              : 'payout_row_count'.tr(
                                  args: ['${profile.paymentMethodCount}'],
                                ),
                          showDivider: false,
                          onTap: () async {
                            if (JobLock.blocks(context)) return;
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const PayoutAccountScreen(),
                              ),
                            );
                            if (mounted) await profile.loadMenuCounts();
                          },
                        ),
                    ],
                  ),
                  ProfileSectionTitle('others'.tr()),
                  ProfileMenuCard(
                    children: [
                      ProfileMenuRow(
                        icon: CommonImages.Map_Point,
                        title: 'saved_addresses'.tr(),
                        subtitle: 'addresses_subtitle'.tr(),
                        trailingText: addressCount == null
                            ? null
                            : '$addressCount Addresses',
                        onTap: () =>
                            AppNavigator.push(context, Routes.savedAddresses),
                      ),
                      ProfileMenuRow(
                        icon: CommonImages.Settings,
                        title: 'settings'.tr(),
                        subtitle: 'settings_subtitle'.tr(),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const SettingsScreen(),
                          ),
                        ),
                      ),
                      ProfileMenuRow(
                        icon: CommonImages.Phone,
                        title: 'help_support'.tr(),
                        subtitle: 'help_subtitle'.tr(),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const HelpSupportScreen(),
                          ),
                        ),
                      ),

                      ProfileMenuRow(
                        icon: CommonImages.Logout,
                        title: 'logout'.tr(),
                        subtitle: 'app_version'.tr(
                          args: [_version.isEmpty ? '—' : _version],
                        ),
                        showDivider: false,
                        onTap: () => _logout(profile),
                      ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

class _AddGstinButton extends StatelessWidget {
  const _AddGstinButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      // A little smaller than a standard button, to sit in the menu row.
      minimumSize: const Size(72, 28),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      foregroundColor: colorsecondary,
      side: BorderSide(color: colorsecondary, width: 1.1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    ),
    child: AppLocalizedText(
      'add_gstin'.tr(),
      style: const TextStyle(
        fontFamily: Fonts.satoshiBold,
        fontSize: Fonts.sizeRegular,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _AddGstinSheet extends StatefulWidget {
  const _AddGstinSheet({required this.provider});

  final ProfileProvider provider;

  @override
  State<_AddGstinSheet> createState() => _AddGstinSheetState();
}

class _AddGstinSheetState extends State<_AddGstinSheet> {
  static final _gstinPattern = RegExp(
    r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$',
  );
  final _controller = TextEditingController();
  bool _showError = false;
  bool _busy = false;

  bool get _isValid => _gstinPattern.hasMatch(_controller.text.trim());

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Verifies the GSTIN with Surepass (as Business Details does), which
  /// also saves it; complete business details are saved too, then the
  /// profile shows it.
  Future<void> _submit() async {
    if (!_isValid) {
      setState(() => _showError = true);
      return;
    }
    setState(() => _busy = true);
    final business = context.read<BusinessDetailsProvider>();
    await business.load();
    business.gstinController.text = _controller.text.trim().toUpperCase();
    // The GSTIN is checked against a business profile; without one the
    // profile's business name lets it be created.
    if (business.businessNameController.text.trim().isEmpty) {
      business.businessNameController.text = widget.provider.businessName;
    }
    final verified = await business.verifyGstin();
    if (!mounted) return;
    if (!verified) {
      setState(() => _busy = false);
      final status = business.gstVerificationStatus;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: AppLocalizedText(
              (business.gstVerificationError ??
                      (status == null
                          ? 'gst_verify_failed'
                          : 'gst_result_$status'))
                  .tr(),
            ),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.red.shade700,
          ),
        );
      return;
    }
    // GST filled the name and address when empty; save complete details.
    if (business.validationErrorKey == null) await business.submit();
    await widget.provider.loadBusiness();
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.provider,
    builder: (context, _) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Material(
        color: colorSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  onPressed: _busy ? null : () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, size: 25),
                  style: IconButton.styleFrom(
                    backgroundColor: themed(0xFFF4F6FA),
                    foregroundColor: themed(0xFF223047),
                    minimumSize: const Size(48, 48),
                  ),
                ),
              ),
              Container(
                width: 104,
                height: 104,
                decoration: BoxDecoration(
                  color: themed(0xFFEFF3FA),
                  shape: BoxShape.circle,
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    AppIcon(
                      CommonImages.Document,
                      size: 58,
                      color: themed(0xFFCAD5E5),
                    ),
                    Positioned(
                      right: 20,
                      bottom: 20,
                      child: AppIcon(
                        CommonImages.pen,
                        size: 30,
                        color: colorregulartext,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              AppLocalizedText(
                'add_gstin'.tr(),
                style: TextStyle(
                  fontFamily: Fonts.satoshiBold,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
              const SizedBox(height: 10),
              AppLocalizedText(
                'add_gstin_description'.tr(),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: Fonts.satoshiRegular,
                  fontSize: Fonts.sizeRegular,
                  height: 1.35,
                  color: themed(0xFF657694),
                ),
              ),
              const SizedBox(height: 22),
              Container(
                height: 62,
                decoration: BoxDecoration(
                  color: themed(0xFFF7F9FC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _showError && !_isValid
                        ? Colors.red.shade400
                        : themed(0xFFE7EBF1),
                  ),
                ),
                child: MovezoTextField(
                  controller: _controller,
                  autofocus: true,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.done,
                  maxLength: 15,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
                    LengthLimitingTextInputFormatter(15),
                    _UpperCaseTextFormatter(),
                  ],
                  decoration: InputDecoration(
                    labelText: 'gstin'.tr(),
                    counterText: '',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 19,
                    ),
                  ),
                  style: TextStyle(
                    fontFamily: Fonts.satoshiMedium,
                    fontSize: Fonts.sizeRegular,
                    color: colorregulartext,
                  ),
                  onChanged: (_) => setState(() => _showError = false),
                  onFieldSubmitted: (_) => _submit(),
                ),
              ),
              if (_showError && !_isValid) ...[
                const SizedBox(height: 7),
                Align(
                  alignment: Alignment.centerLeft,
                  child: AppLocalizedText(
                    'invalid_gstin'.tr(),
                    style: TextStyle(
                      fontFamily: Fonts.satoshiRegular,
                      fontSize: Fonts.sizeRegular,
                      color: Colors.red.shade700,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              MovezoPrimaryButton(
                label: _busy ? 'gst_verifying'.tr() : 'confirm'.tr(),
                icon: null,
                loading: _busy,
                onPressed: _busy || !_isValid ? null : _submit,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(
    text: newValue.text.toUpperCase(),
    selection: newValue.selection,
    composing: TextRange.empty,
  );
}
