import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/routes/app_navigator.dart';
import '../../../core/routes/app_pages.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../payout/screens/payout_account_screen.dart';
import '../../profile/provider/profile_provider.dart';
import '../../vehicle/screens/vehicle_list_screen.dart';
import '../../vehicle/vehicle_expiry.dart';
import '../provider/driver_home_provider.dart';

/// Where one mandatory step stands.
enum ProfileStepState { done, underReview, rejected, missing }

/// One row of the Complete Your Profile checklist.
class ProfileStep {
  const ProfileStep(this.key, this.labelKey, this.state, this.target);

  final String key;
  final String labelKey;
  final ProfileStepState state;

  /// Where the driver fixes it.
  final ProfileStepTarget target;
}

enum ProfileStepTarget { kyc, vehicle, bank }

/// DA-12: while any mandatory document is missing, pending or rejected, the
/// whole app is blocked behind this screen (only the KYC, vehicle and bank
/// flows open from it).
class CompleteProfileGate extends StatelessWidget {
  const CompleteProfileGate({super.key, this.onNext});

  /// Every step verified: the Next button goes on to Home.
  final VoidCallback? onNext;

  /// Every mandatory step is verified (the server may still be approving).
  static bool allVerified(ProfileProvider profile) {
    final steps = stepsOf(profile);
    return steps != null &&
        steps.every((step) => step.state == ProfileStepState.done);
  }

  /// The steps, or null until everything they depend on has loaded (never
  /// block the driver on a failed or unfinished load).
  static List<ProfileStep>? stepsOf(ProfileProvider profile) {
    if (!profile.kycLoaded ||
        profile.vehicleCount == null ||
        profile.paymentMethodCount == null) {
      return null;
    }
    ProfileStepState kyc(String type, bool verified) => verified
        ? ProfileStepState.done
        : profile.isRejected(type)
        ? ProfileStepState.rejected
        : profile.isUnderReview(type)
        ? ProfileStepState.underReview
        : ProfileStepState.missing;

    final vehicleStates = profile.vehicles
        .map((vehicle) => VehicleExpiry.of(vehicle).state)
        .toSet();
    final vehicle = (profile.vehicleCount ?? 0) == 0
        ? ProfileStepState.missing
        : vehicleStates.any(
            (state) => const {
              VehicleExpiryState.active,
              VehicleExpiryState.expiring,
            }.contains(state),
          )
        ? ProfileStepState.done
        : vehicleStates.contains(VehicleExpiryState.underReview)
        ? ProfileStepState.underReview
        : vehicleStates.isEmpty
        // Counted but not listed: trust the count.
        ? ProfileStepState.done
        : ProfileStepState.rejected;

    return [
      ProfileStep(
        'aadhaar',
        'aadhaar',
        kyc('aadhaar', profile.isAadhaarVerified),
        ProfileStepTarget.kyc,
      ),
      ProfileStep(
        'pan',
        'pan',
        kyc('pan', profile.isPanVerified),
        ProfileStepTarget.kyc,
      ),
      ProfileStep(
        'driving_licence',
        'driving_licence',
        kyc('drivingLicence', profile.isLicenceVerified),
        ProfileStepTarget.kyc,
      ),
      ProfileStep(
        'vehicle',
        'vehicle_details',
        vehicle,
        ProfileStepTarget.vehicle,
      ),
      ProfileStep(
        'bank',
        'bank_details',
        (profile.paymentMethodCount ?? 0) > 0
            ? ProfileStepState.done
            : ProfileStepState.missing,
        ProfileStepTarget.bank,
      ),
    ];
  }

  /// Whether the app must be blocked: loaded, and the driver cannot work
  /// yet (a step not done, or the server has not approved the KYC).
  static bool isBlocking(ProfileProvider profile, DriverHomeProvider home) {
    final steps = stepsOf(profile);
    if (steps == null) return false;
    return steps.any((step) => step.state != ProfileStepState.done) ||
        !home.canGoOnline;
  }

  Future<void> _open(BuildContext context, ProfileStepTarget target) async {
    final profile = context.read<ProfileProvider>();
    switch (target) {
      case ProfileStepTarget.kyc:
        await AppNavigator.push(
          context,
          Routes.kycOnboarding,
          arguments: const {'isUpdate': true},
        );
      case ProfileStepTarget.vehicle:
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const VehicleListScreen()),
        );
      case ProfileStepTarget.bank:
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const PayoutAccountScreen()),
        );
    }
    await profile.load();
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileProvider>();
    final steps = stepsOf(profile) ?? const <ProfileStep>[];
    final done = steps
        .where((step) => step.state == ProfileStepState.done)
        .length;
    final allSubmitted = steps.every(
      (step) =>
          step.state == ProfileStepState.done ||
          step.state == ProfileStepState.underReview,
    );
    return Scaffold(
      key: const ValueKey('complete-profile-gate'),
      backgroundColor: colorbackground,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: profile.load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 28),
            children: [
              Icon(
                Icons.verified_user_outlined,
                size: 44,
                color: colorsecondary,
              ),
              const SizedBox(height: 12),
              AppLocalizedText(
                'complete_profile_title'.tr(),
                style: TextStyle(
                  fontFamily: Fonts.satoshiBold,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
              const SizedBox(height: 6),
              AppLocalizedText(
                (allSubmitted
                        ? 'complete_profile_review_body'
                        : 'complete_profile_body')
                    .tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeRegular + 1,
                  color: colorRegularSubText,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        key: const ValueKey('complete-profile-progress'),
                        value: steps.isEmpty ? 0 : done / steps.length,
                        minHeight: 8,
                        backgroundColor: colorAppBarButtonBorder,
                        color: colorStatusGreen,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  AppLocalizedText(
                    'complete_profile_progress'.tr(
                      namedArgs: {'done': '$done', 'total': '${steps.length}'},
                    ),
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular,
                      fontWeight: FontWeight.w600,
                      color: colorregulartext,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              for (final (index, step) in steps.indexed) ...[
                _StepTile(
                  number: index + 1,
                  step: step,
                  onTap: () => _open(context, step.target),
                ),
                const SizedBox(height: 10),
              ],
              if (profile.isLoading)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Center(child: CircularProgressIndicator()),
                ),
              const SizedBox(height: 8),
              // All verified: on to Home.
              if (steps.isNotEmpty && done == steps.length) ...[
                FilledButton(
                  key: const ValueKey('complete-profile-next'),
                  onPressed: onNext,
                  style: FilledButton.styleFrom(
                    backgroundColor: colorsecondary,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                  child: AppLocalizedText(
                    'next'.tr(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              OutlinedButton.icon(
                onPressed: profile.isLoading ? null : profile.load,
                icon: const Icon(Icons.refresh_rounded),
                label: AppLocalizedText('complete_profile_check'.tr()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({
    required this.number,
    required this.step,
    required this.onTap,
  });

  final int number;
  final ProfileStep step;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (statusKey, color, icon, actionKey) = switch (step.state) {
      ProfileStepState.done => (
        'complete_profile_done',
        colorStatusGreen,
        Icons.check_circle_rounded,
        null,
      ),
      ProfileStepState.underReview => (
        'complete_profile_under_review',
        colorStatusAmber,
        Icons.hourglass_top_rounded,
        null,
      ),
      ProfileStepState.rejected => (
        'complete_profile_rejected',
        themed(0xFFC62828),
        Icons.error_rounded,
        'complete_profile_reupload',
      ),
      ProfileStepState.missing => (
        'complete_profile_missing',
        colorRegularSubText,
        Icons.radio_button_unchecked_rounded,
        'complete_profile_upload',
      ),
    };
    return Container(
      key: ValueKey('complete-profile-step-${step.key}-${step.state.name}'),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: step.state == ProfileStepState.rejected
              ? color
              : colorAppBarButtonBorder,
        ),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLocalizedText(
                  '$number. ${step.labelKey.tr()}',
                  translate: false,
                  style: TextStyle(
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
                AppLocalizedText(
                  statusKey.tr(),
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
          if (actionKey != null)
            FilledButton(
              key: ValueKey('complete-profile-action-${step.key}'),
              onPressed: onTap,
              style: FilledButton.styleFrom(
                backgroundColor: colorsecondary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
              child: AppLocalizedText(actionKey.tr()),
            ),
        ],
      ),
    );
  }
}
