import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Lets a new job request show over the lock screen (and wake the screen)
/// while its popup is open, like an incoming call. Off again when the popup
/// closes, so wallet, profile and trip screens always need an unlock.
abstract final class LockScreenRequest {
  static const _channel = MethodChannel('movezo/lock_screen');
  static bool _on = false;

  static Future<void> show(bool on) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    if (_on == on) return;
    _on = on;
    try {
      await _channel.invokeMethod<void>('showOverLockScreen', {'on': on});
    } on PlatformException catch (error) {
      debugPrint('[LockScreen] $error');
    } on MissingPluginException {
      // Widget tests have no Android side.
    }
  }
}
