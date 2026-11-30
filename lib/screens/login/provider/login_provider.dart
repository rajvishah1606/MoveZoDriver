import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/otp_origin.dart';
import '../../../core/routes/app_navigator.dart';
import '../../../core/routes/app_pages.dart';
import '../../../core/services/api_service.dart';
import '../../../core/utils/phone_number_utils.dart';

class LoginProvider extends ChangeNotifier {
  LoginProvider({ApiService? apiService})
    : _apiService = apiService ?? ApiService();

  final loginInput = TextEditingController();
  final ApiService _apiService;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String _getLanguageParam(BuildContext context) {
    final languageCode = context.locale.languageCode;
    switch (languageCode) {
      case 'hi':
        return 'hi';
      case 'gu':
        return 'gu';
      case 'en':
      default:
        return 'en';
    }
  }

  Future<void> requestLoginOtp(BuildContext context) async {
    if (_isLoading) return;
    final input = loginInput.text.trim();

    if (!PhoneNumberUtils.isValidIndianMobile(input)) {
      _showSnackBar(context, 'invalid_phone'.tr());
      return;
    }

    _isLoading = true;
    notifyListeners();

    try {
      final phone = PhoneNumberUtils.toApi(input);
      final body = {'phone': phone};

      final lang = _getLanguageParam(context);

      final endpointWithLang = "${ApiEndpoints.requestOtp}?language=$lang";

      await _apiService.post(endpointWithLang, body);
      if (!context.mounted) return;
      loginInput.clear();
      AppNavigator.pushReplacement(
        context,
        Routes.otp,
        arguments: {'phone': phone, 'origin': OtpOrigin.login},
      );
      // } on ApiException catch (e) {
      //
      //   debugPrint(e.message);
      //
      //   ScaffoldMessenger.of(context).showSnackBar(
      //     SnackBar(
      //       content: Text(e.message),
      //     ),
      //   );
      //
      // }

      // Calls POST /api/v3/auth/otp/request
      // await _apiService.post(endpointWithLang, body);
      // final response = await _apiService.post(endpointWithLang, body);
      //
      //
      // // debugPrint('OTP request successful for phone: $body');
      //
      // if (!context.mounted) return;
      //
      // AppNavigator.push(
      //   context,
      //   '/otp',
      //   arguments: {'phone': "+91$input"},
      // );
    } catch (e) {
      if (context.mounted) {
        _showSnackBar(context, e.toString().replaceAll("Exception: ", ""));
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void _showSnackBar(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: AppLocalizedText(message), backgroundColor: Colors.red),
    );
  }

  void clearInputs() {
    loginInput.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    loginInput.dispose();
    super.dispose();
  }
}
