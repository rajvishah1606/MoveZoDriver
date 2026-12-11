import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';

import '../utils/app_log.dart';
import 'request_notification.dart';
import 'shared_preferences.dart';

/// The new-request popup over other apps (Android, with "Display over other
/// apps" allowed): shown when a request arrives while the app is in the
/// background, in place of the phone's banner. The popup itself is
/// `RequestOverlayCard`; this starts and stops it.
abstract final class RequestOverlay {
  static bool get _supported => !kIsWeb && Platform.isAndroid;

  static const _askedKey = 'overlay_permission_asked';

  /// Whether the driver allowed drawing over other apps.
  static Future<bool> permitted() async {
    if (!_supported) return false;
    try {
      return await FlutterOverlayWindow.isPermissionGranted();
    } catch (_) {
      return false;
    }
  }

  /// Opens the phone's "Display over other apps" page, once.
  static Future<void> askOnce() async {
    if (!_supported || await permitted()) return;
    try {
      final asked = await AppPreferences.getFlag(_askedKey);
      if (asked) return;
      await AppPreferences.setFlag(_askedKey, true);
      await FlutterOverlayWindow.requestPermission();
    } catch (error) {}
  }

  /// Shows [request] as the popup; false when it can't be (not allowed, no
  /// details), so the caller falls back to the banner.
  static Future<bool> show(
    RequestNotificationContent? request,
    Map<String, dynamic> push,
  ) async {
    if (!_supported || request == null || request.overlay.isEmpty) {
      return false;
    }
    try {
      if (!await permitted()) {
        AppLog.push('overlay: permission not granted');
        return false;
      }
      if (await FlutterOverlayWindow.isActive()) {
        await FlutterOverlayWindow.closeOverlay();
      }
      await FlutterOverlayWindow.showOverlay(
        height: WindowSize.fullCover,
        width: WindowSize.matchParent,
        alignment: OverlayAlignment.center,
        flag: OverlayFlag.defaultFlag,
        overlayTitle: 'New request',
        overlayContent: 'Answer it before the time runs out',
        enableDrag: false,
      );
      // The popup's engine needs a moment before it can listen.
      await Future<void>.delayed(const Duration(milliseconds: 700));
      await FlutterOverlayWindow.shareData(
        jsonEncode({'overlay': request.overlay, 'push': push}),
      );
      // From a closed app the plugin may accept the call and show nothing:
      // only a popup that is really up counts, else the banner stays.
      final active = await FlutterOverlayWindow.isActive();
      AppLog.push('overlay shown: $active');
      return active;
    } catch (error) {
      AppLog.error('overlay failed', error);
      return false;
    }
  }

  /// Takes the popup down (the request was answered or closed).
  static Future<void> hide() async {
    if (!_supported) return;
    try {
      if (await FlutterOverlayWindow.isActive()) {
        await FlutterOverlayWindow.closeOverlay();
      }
    } catch (_) {
      // Nothing to close.
    }
  }
}
