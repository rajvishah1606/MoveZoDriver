import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/core/constants/color_constant.dart';

import 'shared_preferences.dart';
import '../routes/app_navigator.dart';
import '../routes/app_pages.dart';
import 'package:movezodriver/core/constants/common_font.dart';

class AuthSessionManager {
  const AuthSessionManager._();

  static bool _isHandlingUnauthorized = false;

  static Future<void> handleUnauthorized() async {
    if (_isHandlingUnauthorized) return;
    _isHandlingUnauthorized = true;
    try {
      // Keep the job in progress: the same partner signing back in resumes it.
      await AppPreferences.clearSession(keepTripState: true);

      final context = AppNavigator.navigatorKey.currentContext;
      if (context == null || !context.mounted) return;

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: AppLocalizedText('session_expired_title'.tr()),
          content: AppLocalizedText(
            'please_login_again'.tr(),
            style: TextStyle(
              fontSize: Fonts.sizeRegular,
              color: colorregulartext,
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => AppNavigator.pop(dialogContext),
              child: AppLocalizedText('ok'.tr()),
            ),
          ],
        ),
      );

      final navigationContext = AppNavigator.navigatorKey.currentContext;
      if (navigationContext != null && navigationContext.mounted) {
        unawaited(
          AppNavigator.pushAndRemoveUntil(navigationContext, Routes.login),
        );
      }
    } finally {
      _isHandlingUnauthorized = false;
    }
  }
}
