import 'dart:async';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:http/http.dart' as http;

import '../routes/app_navigator.dart';
import 'api_service.dart';

/// Turns "the request never got through" into one readable message, for
/// every HTTP call.
abstract final class NetworkGuard {
  static const messageKey = 'no_internet';

  static OverlayEntry? _banner;
  static Timer? _bannerTimer;

  /// Runs [send]. With no connection it throws an [ApiException] saying so
  /// and, with [notify], also shows it over the current screen. [notify] is
  /// off where the screen already shows the error below its field.
  static Future<T> run<T>(
    Future<T> Function() send, {
    bool notify = true,
  }) async {
    try {
      return await send();
    } on SocketException {
      throw _offline(notify);
    } on http.ClientException {
      throw _offline(notify);
    } on TimeoutException {
      throw _offline(notify);
    }
  }

  static ApiException _offline(bool notify) {
    if (notify) _showBanner();
    return ApiException(statusCode: 0, message: messageKey.tr());
  }

  /// One banner at a time, however many requests fail together. It sits
  /// above sheets and dialogs too.
  static void _showBanner() {
    // No screen to show it on (e.g. a background isolate).
    final overlay = AppNavigator.navigatorKey.currentState?.overlay;
    if (overlay == null) return;
    _bannerTimer?.cancel();
    _bannerTimer = Timer(const Duration(seconds: 3), _hideBanner);
    if (_banner != null) return;
    _banner = OverlayEntry(
      builder: (context) => Positioned(
        top: MediaQuery.paddingOf(context).top + 8,
        left: 16,
        right: 16,
        child: IgnorePointer(
          child: Material(
            color: Colors.red.shade700,
            borderRadius: BorderRadius.circular(8),
            elevation: 6,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const Icon(Icons.wifi_off_rounded, color: Colors.white),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      messageKey.tr(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: Fonts.sizeRegular,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    overlay.insert(_banner!);
  }

  static void _hideBanner() {
    _banner?.remove();
    _banner = null;
  }
}
