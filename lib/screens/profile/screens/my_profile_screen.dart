import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/name_utils.dart';
import '../../../core/constants/color_constant.dart';
import '../../../core/routes/app_navigator.dart';
import '../../../core/routes/app_pages.dart';
import '../../kyc/provider/kyc_provider.dart';
import '../../kyc/widgets/kyc_verification_tabs.dart';
import '../../kyc/widgets/kyc_stored_documents.dart';
import '../../kyc/widgets/licence_class_picker.dart';
import '../../../core/services/surepass_kyc_service.dart';
import '../provider/profile_provider.dart';
import '../widgets/profile_components.dart';
import '../../../core/widgets/movezo_surface_card.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';

class MyProfileScreen extends StatefulWidget {
  const MyProfileScreen({super.key});
  @override
  State<MyProfileScreen> createState() => _MyProfileScreenState();
}

class _MyProfileScreenState extends State<MyProfileScreen> {
  /// The KYC tabs wait for each document's state, so they don't flash up
  /// for documents that are already verified.
  bool _kycReady = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadProfile());
  }

  /// Each KYC document's state for the Manual / DigiLocker tabs.
  Future<void> _loadKyc() async {
    final kyc = context.read<KycProvider>();
    await Future.wait([
      kyc.loadKyc(),
      kyc.loadStoredDocuments(),
      kyc.loadDocumentStatuses(),
    ]);
    if (mounted) setState(() => _kycReady = true);
  }

  /// After a manual submit or DigiLocker: the cards and tabs show the new
  /// states (Pending until an admin approves, then Verified).
  Future<void> _refreshKyc() async {
    await Future.wait([context.read<ProfileProvider>().load(), _loadKyc()]);
  }

  Future<void> _loadProfile() async {
    final provider = context.read<ProfileProvider>();
    await Future.wait([provider.load(), _loadKyc()]);
    if (!mounted || provider.errorMessage == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: AppLocalizedText(provider.errorMessage!),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade700,
        ),
      );
  }

  /// Some document is neither verified nor with an admin: the tabs ask
  /// for it.
  static bool _needsKyc(KycProvider kyc) =>
      !KycStoredDocument.types.every(kyc.isSubmitted);

  static bool _isVerified(ProfileProvider profile, String type) =>
      switch (type) {
        'aadhaar' => profile.isAadhaarVerified,
        'pan' => profile.isPanVerified,
        _ => profile.isLicenceVerified,
      };

  /// PAN and licence card details from the saved KYC.
  static Map<String, List<(String, String)>> _cardDetails(
    ProfileProvider profile,
  ) => {
    'pan': [('pan_number', profile.kycValue('panNumber'))],
    'drivingLicence': [
      ('kyc_card_dl_no', profile.kycValue('drivingLicenceNumber')),
      (
        'kyc_card_valid_till',
        _cardDate(profile.kycValue('drivingLicenceExpiryDate')),
      ),
    ],
  };

  /// "2034-05-12" as on the card, "12/05/2034".
  static String _cardDate(String value) {
    final date = DateTime.tryParse(value);
    return date == null ? value : DateFormat('dd/MM/yyyy').format(date);
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileProvider>();
    final kyc = context.watch<KycProvider>();
    return Scaffold(
      backgroundColor: colorbackground,
      body: SafeArea(
        child: profile.isLoading && profile.user.isEmpty
            ? Center(child: CircularProgressIndicator(color: colorsecondary))
            // Pull to refresh: e.g. a document the admin approved since
            // shows Verified (read from GET /users/me/kyc).
            : RefreshIndicator(
                onRefresh: _refreshKyc,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(25, 8, 25, 24),
                  children: [
                    ProfilePageHeader(
                      title: 'my_profile'.tr(),
                      subtitle: 'profile_subtitle'.tr(),
                      action: IconButton(
                        onPressed: () =>
                            AppNavigator.push(context, Routes.editProfile),
                        icon: const AppIcon(CommonImages.pen, size: 19),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Center(
                      child: Container(
                        width: 106,
                        height: 106,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: themed(0xFFE8ECF7),
                          border: Border.all(color: colorsecondary, width: 3),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: profile.profileImageUrl.isEmpty
                            ? AppIcon(
                                CommonImages.User,
                                color: colorsecondary,
                                size: 56,
                              )
                            : Image.network(
                                profile.profileImageUrl,
                                headers: profile.imageHeaders,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => AppIcon(
                                  CommonImages.User,
                                  color: colorsecondary,
                                  size: 56,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    MovezoSurfaceCard(
                      padding: const EdgeInsets.all(13),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: ProfileReadOnlyField(
                                  label: 'first_name'.tr(),
                                  value: capitalizeName(
                                    profile.user['firstName']?.toString() ?? '',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: ProfileReadOnlyField(
                                  label: 'last_name'.tr(),
                                  value: capitalizeName(
                                    profile.user['lastName']?.toString() ?? '',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 15),
                          ProfileReadOnlyField(
                            label: 'phone'.tr(),
                            value: profile.phone,
                          ),
                          const SizedBox(height: 15),
                          ProfileReadOnlyField(
                            label: 'dob'.tr(),
                            value: profile.dateOfBirth,
                            icon: Icons.calendar_today_outlined,
                          ),
                          const SizedBox(height: 15),
                          ProfileReadOnlyField(
                            label: 'email'.tr(),
                            value: profile.email,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    AppLocalizedText(
                      'kyc_details'.tr(),
                      style: const TextStyle(
                        fontSize: Fonts.sizeBold,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Verified documents (and ones Pending with an admin) as
                    // ID cards (Aadhaar, PAN, licence): masked numbers only,
                    // never the uploaded images.
                    for (final type in KycStoredDocument.types)
                      if (_isVerified(profile, type) ||
                          profile.isUnderReview(type)) ...[
                        KycDetailsCard(
                          type: type,
                          verified: !profile.isUnderReview(type),
                          pending: profile.isUnderReview(type),
                          details: [
                            for (final detail in maskedKycDetails(
                              type == 'aadhaar'
                                  ? [('aadhaar_number', profile.maskedAadhaar)]
                                  : _cardDetails(profile)[type]!,
                            ))
                              if (detail.$2.trim().isNotEmpty) detail,
                          ],
                        ),
                        const SizedBox(height: 15),
                      ],
                    // The classes on a verified licence; a vehicle's licence
                    // type must be one of them.
                    if (_kycReady && kyc.isLicenceDone) ...[
                      LicenceClassesCard(onChanged: _refreshKyc),
                      const SizedBox(height: 15),
                    ],
                    // Any document still missing: asked for right here, no
                    // button to tap (Manual / DigiLocker tabs, or Manual only
                    // once DigiLocker was used).
                    if (_kycReady && _needsKyc(kyc)) ...[
                      const SizedBox(height: 4),
                      MovezoSurfaceCard(
                        padding: const EdgeInsets.all(13),
                        child: KycVerificationTabs(onChanged: _refreshKyc),
                      ),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}
