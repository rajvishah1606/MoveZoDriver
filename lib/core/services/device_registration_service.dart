import '../constants/api_endpoints.dart';
import 'api_service.dart';

class DriverDeviceRegistration {
  const DriverDeviceRegistration({
    required this.token,
    required this.platform,
    required this.deviceId,
    required this.appVersion,
    required this.deviceName,
  });

  final String token;
  final String platform;
  final String deviceId;
  final String appVersion;
  final String deviceName;

  Map<String, dynamic> toJson() => {
    'token': token,
    'platform': platform,
    'deviceId': deviceId,
    'appVersion': appVersion,
    'deviceName': deviceName,
  };
}

class DeviceRegistrationService {
  DeviceRegistrationService({ApiService? apiService})
    : _apiService = apiService ?? ApiService();

  final ApiService _apiService;

  /// POST /api/v3/users/me/device (V3 driver token). Throws when the
  /// server doesn't confirm it (`status: false` or `registered: false`).
  Future<void> register(DriverDeviceRegistration registration) async {
    final response = await _apiService.post(
      ApiEndpoints.registerDriverDevice,
      registration.toJson(),
      requiresAuth: true,
    );
    final data = response is Map ? response['data'] : null;
    if (response is Map && response['status'] == false ||
        data is Map && data['registered'] == false) {
      throw ApiException(
        statusCode: 0,
        message: response is Map
            ? response['message']?.toString() ?? 'Device not registered'
            : 'Device not registered',
      );
    }
  }
}
