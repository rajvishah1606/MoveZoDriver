import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/push_notification_service.dart';
import '../../../core/services/shared_preferences.dart';

class OtpProvider extends ChangeNotifier {
  OtpProvider({ApiService? apiService})
    : _apiService = apiService ?? ApiService();

  final ApiService _apiService;
  final otpControllers = List.generate(5, (_) => TextEditingController());
  final otpFocusNodes = List.generate(5, (_) => FocusNode());

  /// How long before "Send Again" is offered.
  static const resendCooldownSeconds = 30;

  bool _isLoading = false;
  bool _isResending = false;
  String? _errorMessage;
  Timer? _resendTimer;
  int _resendSecondsLeft = resendCooldownSeconds;

  bool get isLoading => _isLoading;
  bool get isResending => _isResending;
  String? get errorMessage => _errorMessage;

  /// Seconds until "Send Again" is offered; 0 once it can be used.
  int get resendSecondsLeft => _resendSecondsLeft;
  bool get canResend => _resendSecondsLeft == 0 && !_isResending;

  /// "00:30": the countdown as shown on the screen.
  String get resendCountdownLabel {
    final minutes = (_resendSecondsLeft ~/ 60).toString().padLeft(2, '0');
    final seconds = (_resendSecondsLeft % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  /// The language the server sends the OTP SMS in.
  static String languageParam(String languageCode) =>
      languageCode == 'hi' || languageCode == 'gu' ? languageCode : 'en';

  /// Starts (or restarts) the 30 second wait before "Send Again". The
  /// listeners are told by each tick.
  void startResendTimer() {
    _resendTimer?.cancel();
    _resendSecondsLeft = resendCooldownSeconds;
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _resendSecondsLeft = (_resendSecondsLeft - 1).clamp(
        0,
        resendCooldownSeconds,
      );
      if (_resendSecondsLeft == 0) timer.cancel();
      notifyListeners();
    });
  }

  void stopResendTimer() {
    _resendTimer?.cancel();
    _resendTimer = null;
  }

  /// Asks the server for a new code for [phone] (POST /auth/otp/request, the
  /// request the login screen makes) and restarts the 30 second wait. False
  /// when it is still counting down, already sending, or the request fails
  /// ([errorMessage] says why).
  Future<bool> resendOtp({
    required String phone,
    required String language,
  }) async {
    if (!canResend) return false;
    _isResending = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await _apiService.post(
        '${ApiEndpoints.resendOtp}?language=${languageParam(language)}',
        {'phone': phone.trim()},
      );
      clearOtp();
      startResendTimer();
      return true;
    } on ApiException catch (error) {
      _errorMessage = error.message;
      return false;
    } catch (_) {
      return false;
    } finally {
      _isResending = false;
      notifyListeners();
    }
  }

  bool get isOtpComplete =>
      otpControllers.every((controller) => controller.text.length == 1);
  String get otp => otpControllers.map((controller) => controller.text).join();

  void clearOtp() {
    for (final controller in otpControllers) {
      controller.clear();
    }
  }

  Future<bool> verifyOtp({required String phone, required String otp}) async {
    _setLoading(true);
    _errorMessage = null;
    try {
      final response = await _apiService.post(ApiEndpoints.verifyOtp, {
        'phone': phone.trim(),
        'otp': otp.trim(),
        // Required for driver login: this installation's ID, the same one
        // sent when the device is registered for push notifications.
        'deviceId': await AppPreferences.getOrCreateInstallationId(),
      });
      final data = _validateResponse(response);
      final accessToken = data['accessToken']?.toString() ?? '';
      final refreshToken = data['refreshToken']?.toString() ?? '';
      if (accessToken.isEmpty || refreshToken.isEmpty) {
        throw ApiException(
          statusCode: 0,
          message: 'Authentication tokens are missing',
        );
      }

      final userValue = data['user'];
      final user = userValue is Map
          ? Map<String, dynamic>.from(userValue)
          : null;
      await AppPreferences.saveSession(
        accessToken: accessToken,
        refreshToken: refreshToken,
        user: user,
      );
      unawaited(PushNotificationService.instance.activateForSignedInUser());
      return true;
    } on ApiException catch (error) {
      _errorMessage = error.message;
      return false;
    } catch (_) {
      return false;
    } finally {
      _setLoading(false);
    }
  }

  Map<String, dynamic> _validateResponse(dynamic response) {
    if (response is! Map) {
      throw ApiException(statusCode: 0, message: 'Invalid server response');
    }
    final statusCode =
        int.tryParse(response['statusCode']?.toString() ?? '') ?? 0;
    if (response['status'] != true ||
        (statusCode != 0 && statusCode != 200 && statusCode != 201)) {
      final error = response['error'];
      final message = error is Map
          ? error['message']?.toString()
          : response['message']?.toString();
      throw ApiException(
        statusCode: statusCode,
        message: message ?? 'OTP verification failed',
      );
    }
    final data = response['data'];
    if (data is! Map) {
      throw ApiException(
        statusCode: statusCode,
        message: 'OTP data is missing',
      );
    }
    return Map<String, dynamic>.from(data);
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    for (final focusNode in otpFocusNodes) {
      focusNode.dispose();
    }
    for (final controller in otpControllers) {
      controller.dispose();
    }
    super.dispose();
  }
}
