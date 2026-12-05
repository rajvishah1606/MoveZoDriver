import 'dart:async';

import 'package:easy_localization/easy_localization.dart';

import 'shared_preferences.dart';
import '../routes/app_navigator.dart';
import '../routes/app_pages.dart';
import '../widgets/movezo_dialog.dart';

class AuthSessionManager {
  const AuthSessionManager._();

  static bool _isHandlingUnauthorized = false;

  static Future<void> handleUnauthorized() async {
    if (_isHandlingUnauthorized) return;
    _isHandlingUnauthorized = true;
    try {
      await AppPreferences.clearSession();

      final context = AppNavigator.navigatorKey.currentContext;
      if (context == null || !context.mounted) return;

      await showMovezoDialog<void>(
        context,
        title: 'session_expired_title'.tr(),
        message: 'please_login_again'.tr(),
        dismissible: false,
        actions: [
          MovezoDialogAction(label: 'ok'.tr(), value: null, primary: true),
        ],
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
