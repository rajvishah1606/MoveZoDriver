import '../../../core/widgets/field_error_text.dart';
import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/utils/phone_number_utils.dart';
import '../../../core/widgets/legal_consent_checkbox.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/otp_origin.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/routes/app_navigator.dart';
import '../../../core/routes/app_pages.dart';
import '../../../core/utlis/input_validators.dart';
import '../../../core/widgets/movezo_auth_header.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../../core/widgets/movezo_mobile_number_field.dart';
import '../../../core/widgets/movezo_surface_card.dart';
import '../../../core/widgets/movezo_field_decoration.dart';
import '../provider/signup_provider.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});
  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _referral = TextEditingController();
  bool _registerAsBusiness = false;
  bool _showErrors = false;
  bool _acceptedTerms = false;

  /// What the server said, shown below the field it is about.
  String? _serverError;
  TextEditingController? _serverErrorField;

  @override
  void dispose() {
    for (final controller in [
      _firstName,
      _lastName,
      _phone,
      _email,
      _referral,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final signupProvider = context.watch<SignupProvider>();
    return Scaffold(
      backgroundColor: colorbackground,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(25, 0, 25, 28),
          child: Form(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MovezoAuthHeader(
                  title: 'signup'.tr(),
                  subtitle: 'signup_subtitle'.tr(),
                ),
                const SizedBox(height: 15),
                MovezoSurfaceCard(
                  padding: const EdgeInsets.all(13),
                  child: Column(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _field(
                              _firstName,
                              'first_name',
                              maxLength: 30,
                              error: _firstNameError,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: _field(
                              _lastName,
                              'last_name',
                              maxLength: 30,
                              error: _lastNameError,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 15),
                      _mobileField(),
                      const SizedBox(height: 15),
                      // Optional.
                      _field(
                        _email,
                        'email_optional',
                        keyboardType: TextInputType.emailAddress,
                        error: _emailError,
                        maxLength: InputValidators.maxEmailLength,
                      ),
                      const SizedBox(height: 15),
                      _field(_referral, 'referral_code_question'),
                      const SizedBox(height: 15),
                      Row(
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: Checkbox(
                              value: _registerAsBusiness,
                              activeColor: colorsecondary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(3),
                              ),
                              onChanged: (value) => setState(
                                () => _registerAsBusiness = value ?? false,
                              ),
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: AppLocalizedText(
                              'register_as_business'.tr(),
                              style: TextStyle(
                                fontSize: Fonts.sizeRegular,
                                color: colorregulartext,
                                fontFamily: Fonts.satoshiRegular,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 15),
                      LegalConsentCheckbox(
                        value: _acceptedTerms,
                        hasError: _showErrors,
                        onChanged: (v) => setState(() => _acceptedTerms = v),
                      ),
                      if (_showErrors && !_acceptedTerms)
                        FieldErrorText('consent_required'.tr()),
                      if (_serverErrorFor(null) case final message?)
                        FieldErrorText(message),
                      const SizedBox(height: 15),
                      MovezoPrimaryButton(
                        label: signupProvider.isLoading
                            ? 'please_wait'.tr()
                            : 'signup'.tr(),
                        onPressed: signupProvider.isLoading
                            ? null
                            : _submitRegistration,
                      ),
                    ],
                  ),
                ),

                // Padding(
                //   padding: EdgeInsets.symmetric(vertical: 15),
                //   child: Center(
                //     child: Text(
                //       'or'.tr(),
                //       style: const TextStyle(
                //         color: Color(0xFF666666),
                //         fontSize: Fonts.sizeBold,
                //         fontWeight: FontWeight.w600,
                //       ),
                //     ),
                //   ),
                // ),
                // _socialButton(Icons.apple, 'continue_apple'.tr()),
                // const SizedBox(height: 10),
                // _socialButton(
                //   Icons.g_mobiledata_rounded,
                //   'continue_google'.tr(),
                //   iconColor: const Color(0xFF4285F4),
                // ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submitRegistration() async {
    setState(() {
      _showErrors = true;
      _serverError = null;
    });
    // Field errors show below their fields.
    if (_phoneError != null ||
        _firstNameError != null ||
        _lastNameError != null ||
        _emailError != null) {
      return;
    }
    // Its error shows below the checkbox.
    if (!_acceptedTerms) return;

    final phone = '+91${_phone.text.trim()}';
    final provider = context.read<SignupProvider>();
    final success = await provider.register(
      firstName: _firstName.text,
      lastName: _lastName.text,
      phone: phone,
      email: _email.text,
      referralCode: _referral.text,
      isBusiness: _registerAsBusiness,
    );
    if (!mounted) return;
    if (success) {
      _firstName.clear();
      _lastName.clear();
      _phone.clear();
      _email.clear();
      _referral.clear();
      _registerAsBusiness = false;
      _acceptedTerms = false;
      _showErrors = false;
      AppNavigator.pushReplacement(
        context,
        Routes.otp,
        arguments: {'phone': phone, 'origin': OtpOrigin.registration},
      );
    } else {
      _showServerError(provider.errorMessage ?? 'network_error'.tr());
    }
  }

  /// A message that names no field shows above the Sign Up button.
  void _showServerError(String message) {
    final text = message.toLowerCase();
    setState(() {
      _serverError = message;
      _serverErrorField = text.contains('email')
          ? _email
          : text.contains('referral')
          ? _referral
          : text.contains('phone') ||
                text.contains('mobile') ||
                text.contains('number')
          ? _phone
          : null;
    });
  }

  String? _serverErrorFor(TextEditingController? field) =>
      _serverErrorField == field ? _serverError : null;

  void _onFieldChanged(String _) {
    if (_showErrors) setState(() => _serverError = null);
  }

  String? get _phoneError => PhoneNumberUtils.isValidIndianMobile(_phone.text)
      ? null
      : 'invalid_phone';

  String? get _firstNameError => _firstName.text.trim().isEmpty
      ? 'field_required'
      : InputValidators.isValidPersonName(_firstName.text)
      ? null
      : 'invalid_first_name';

  /// The last name is optional; a typed one must be a name.
  String? get _lastNameError =>
      _lastName.text.trim().isNotEmpty &&
          !InputValidators.isValidPersonName(_lastName.text, min: 1)
      ? 'invalid_last_name'
      : null;

  /// Email is optional; a typed one must be valid.
  String? get _emailError =>
      InputValidators.optionalEmail(_email.text, 'invalid_email');

  Widget _mobileField() => MovezoMobileNumberField(
    controller: _phone,
    errorText: _showErrors
        ? _phoneError?.tr() ?? _serverErrorFor(_phone)
        : null,
    onChanged: _onFieldChanged,
  );

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboardType,
    String? error,
    int? maxLength,
  }) {
    final message = _showErrors
        ? error?.tr() ?? _serverErrorFor(controller)
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 50,
          decoration: _fieldDecoration(hasError: message != null),
          child: TextFormField(
            controller: controller,
            keyboardType: keyboardType,
            inputFormatters: [
              if (maxLength != null)
                LengthLimitingTextInputFormatter(maxLength),
            ],
            textAlignVertical: TextAlignVertical.center,
            style: TextStyle(
              color: colorregulartext,
              fontFamily: Fonts.satoshiRegular,
              fontSize: Fonts.sizeRegular,
              fontWeight: FontWeight.w400,
            ),
            onChanged: _onFieldChanged,
            decoration: _decoration(label),
          ),
        ),
        if (message != null) FieldErrorText(message),
      ],
    );
  }

  BoxDecoration _fieldDecoration({required bool hasError}) => BoxDecoration(
    color: colorSurface,
    borderRadius: BorderRadius.circular(7),
    border: Border.all(color: hasError ? Colors.redAccent : themed(0xFFEEEEEE)),
  );

  InputDecoration _decoration(String label) =>
      MovezoFieldDecoration.build(label: label.tr());
}
