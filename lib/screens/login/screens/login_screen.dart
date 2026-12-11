import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/routes/app_navigator.dart';
import '../../../core/routes/app_pages.dart';
import '../../../core/widgets/movezo_auth_header.dart';
import '../../../core/widgets/movezo_mobile_number_field.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../../core/widgets/movezo_surface_card.dart';
import '../provider/login_provider.dart';

/// [prompt] split so that [link] (the sign-up wording inside it) gets
/// [linkStyle]. Without the link in the text, the prompt is shown whole.
@visibleForTesting
List<TextSpan> signUpPromptSpans(
  String prompt,
  String link,
  TextStyle linkStyle,
) {
  final start = link.isEmpty ? -1 : prompt.lastIndexOf(link);
  if (start < 0) return [TextSpan(text: prompt)];
  final end = start + link.length;
  return [
    if (start > 0) TextSpan(text: prompt.substring(0, start)),
    TextSpan(text: link, style: linkStyle),
    if (end < prompt.length) TextSpan(text: prompt.substring(end)),
  ];
}

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LoginProvider>();

    return Scaffold(
      // backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      backgroundColor: colorbackground,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 25),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MovezoAuthHeader(
                title: "login".tr(),
                subtitle: "auth_subtitle".tr(),
              ),
              const SizedBox(height: 15),

              MovezoSurfaceCard(
                padding: const EdgeInsets.all(13),
                child: Column(
                  children: [
                    // Custom Text Field Form Component
                    MovezoMobileNumberField(
                      controller: provider.loginInput,
                      errorText: provider.error,
                      onChanged: (_) => provider.clearError(),
                    ),
                    const SizedBox(height: 15),

                    // Login Action trigger
                    MovezoPrimaryButton(
                      label: provider.isLoading ? 'Please wait…' : 'login'.tr(),
                      loading: provider.isLoading,
                      onPressed: provider.isLoading
                          ? null
                          : () => provider.requestLoginOtp(context),
                    ),
                  ],
                ),
              ),

              // _buildSocialSection(),

              // Redirect Footer Link target -> Standalone SignupScreen
              Padding(
                padding: const EdgeInsets.only(top: 15.0),
                child: Center(
                  child: GestureDetector(
                    onTap: () {
                      provider.clearError();
                      AppNavigator.push(context, Routes.signup);
                    },
                    // "Don't have an account? " in grey, "SignUp" in the
                    // primary colour.
                    child: Text.rich(
                      TextSpan(
                        style: TextStyle(
                          color: colorDarkGrey,
                          fontWeight: FontWeight.w600,
                          fontSize: Fonts.sizeBold,
                        ),
                        children: signUpPromptSpans(
                          "not_account_SignUp".tr(),
                          "signup_link".tr(),
                          TextStyle(color: colorPrimary),
                        ),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
