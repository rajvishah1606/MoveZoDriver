import '../../../core/utlis/input_validators.dart';
import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../kyc/widgets/kyc_form_components.dart';
import '../provider/profile_provider.dart';
import '../widgets/profile_components.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  bool _showErrors = false;

  String? _nameError(ProfileProvider profile, String value, String invalidKey) {
    if (!_showErrors || profile.identityLocked) return null;
    if (value.trim().isEmpty) return 'field_required'.tr();
    return InputValidators.isValidPersonName(value) ? null : invalidKey.tr();
  }

  void _onChanged(String _) {
    if (_showErrors) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<ProfileProvider>().prepareEdit(),
    );
  }

  void _error(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: AppLocalizedText(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.red.shade700,
      ),
    );
  Future<void> _submit(ProfileProvider provider) async {
    FocusScope.of(context).unfocus();
    // Field errors show below their fields.
    setState(() => _showErrors = true);
    if (!provider.isEditValid ||
        provider.editFieldErrorKey != null ||
        provider.dateOfBirthErrorKey() != null) {
      return;
    }
    final success = await provider.updateProfile();
    if (!mounted) return;
    if (!success) {
      _error(provider.errorMessage ?? 'network_error'.tr());
      return;
    }
    provider.resetEditForm();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileProvider>();
    return PopScope(
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) profile.resetEditForm();
      },
      child: Scaffold(
        backgroundColor: colorbackground,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(25, 8, 25, 20),
                  children: [
                    ProfilePageHeader(
                      title: 'edit_profile'.tr(),
                      subtitle: 'profile_subtitle'.tr(),
                    ),
                    const SizedBox(height: 18),
                    Center(
                      child: KycProfileImagePicker(
                        initialImageUrl: profile.profileImageUrl,
                        onSelected: (image) async {
                          final success = await profile.uploadProfileImage(
                            image,
                          );
                          if (!mounted) return;
                          if (!success) {
                            _error(
                              profile.errorMessage ??
                                  'Unable to upload profile image',
                            );
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: colorSurface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: KycTextField(
                                  label: 'first_name',
                                  controller: profile.firstNameController,
                                  onChanged: _onChanged,
                                  errorText: _nameError(
                                    profile,
                                    profile.firstNameController.text,
                                    'invalid_first_name',
                                  ),
                                  lockedNote: profile.identityLocked
                                      ? 'name_locked_after_kyc'
                                      : null,
                                  // Each word starts with a capital as typed.
                                  textCapitalization: TextCapitalization.words,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: KycTextField(
                                  label: 'last_name',
                                  controller: profile.lastNameController,
                                  onChanged: _onChanged,
                                  errorText: _nameError(
                                    profile,
                                    profile.lastNameController.text,
                                    'invalid_last_name',
                                  ),
                                  lockedNote: profile.identityLocked
                                      ? 'name_locked_after_kyc'
                                      : null,
                                  // Each word starts with a capital as typed.
                                  textCapitalization: TextCapitalization.words,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 15),
                          // The login number can't be changed here.
                          KycTextField(
                            key: const ValueKey('edit-profile-phone'),
                            label: 'phone',
                            controller: profile.phoneController,
                            lockedNote: 'phone_locked_note',
                          ),
                          const SizedBox(height: 15),
                          KycTextField(
                            label: 'dob',
                            controller: profile.dateOfBirthController,
                            onChanged: _onChanged,
                            errorText: _showErrors
                                ? profile.dateOfBirthErrorKey()?.tr()
                                : null,
                            icon: Icons.calendar_today_outlined,
                            birthDate: true,
                            lockedNote:
                                profile.identityLocked && profile.hasDateOfBirth
                                ? 'dob_locked_after_kyc'
                                : null,
                          ),
                          const SizedBox(height: 15),
                          KycTextField(
                            label: 'email_optional',
                            controller: profile.emailController,
                            onChanged: _onChanged,
                            errorText: _showErrors
                                ? InputValidators.optionalEmail(
                                    profile.emailController.text,
                                    'invalid_email',
                                  )?.tr()
                                : null,
                            keyboardType: TextInputType.emailAddress,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(25, 8, 25, 16),
                child: MovezoPrimaryButton(
                  label: (profile.isSaving ? 'please_wait' : 'submit').tr(),
                  onPressed: profile.isSaving ? null : () => _submit(profile),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
