import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Console logs for debugging (debug/profile builds only; silent in release).
/// Secrets (tokens, passwords, OTPs) are masked before printing.
abstract final class AppLog {
  static const _maxLength = 1200;
  static final _secret = RegExp(
    r'''("?(?:access_?token|refresh_?token|token|fcmToken|password|otp|authorization)"?\s*[:=]\s*)("[^"]*"|[^,}\s]+)''',
    caseSensitive: false,
  );

  static void _out(String tag, String message) {
    if (kReleaseMode) return;
    var text = message.replaceAllMapped(_secret, (m) => '${m[1]}"***"');
    if (text.length > _maxLength) {
      text = '${text.substring(0, _maxLength)}… (${text.length} chars)';
    }
    debugPrint('[$tag] $text');
  }

  static void api(String message) => _out('API', message);
  static void socket(String message) => _out('SOCKET', message);
  static void push(String message) => _out('PUSH', message);
  static void nav(String message) => _out('NAV', message);
  static void app(String message) => _out('APP', message);
  static void error(String message, [Object? error, StackTrace? stack]) => _out(
    'ERROR',
    '$message${error == null ? '' : ' · $error'}'
        '${stack == null ? '' : '\n$stack'}',
  );
}

/// Logs every screen push/pop/replace.
class AppLogNavigatorObserver extends NavigatorObserver {
  String _name(Route<dynamic>? r) =>
      r?.settings.name ?? r?.runtimeType.toString() ?? 'none';

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      AppLog.nav('push ${_name(route)} (from ${_name(previousRoute)})');

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      AppLog.nav('pop ${_name(route)} (back to ${_name(previousRoute)})');

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      AppLog.nav('replace ${_name(oldRoute)} -> ${_name(newRoute)}');
}
