import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/vehicle_expiry_reminders.dart';
import '../vehicle_capability.dart';
import '../vehicle_expiry.dart';
import '../../../core/services/shared_preferences.dart';

/// Result of the backend's Surepass RC lookup. A live lookup for autofill
/// only: it creates no vehicle and does not replace admin review.
class RcVerification {
  const RcVerification({
    required this.verified,
    required this.registrationNumber,
    this.rcStatus,
    this.vehicleClass,
    this.bodyType,
    this.fuelType,
    this.makerModel,
    this.ownerName,
    this.registrationCardNumber,
    this.insurancePolicyNumber,
    this.fitnessValidUntil,
    this.insuranceValidUntil,
    this.pollutionValidUntil,
    this.pollutionCertificateNumber,
  });

  /// True only for an ACTIVE RC whose number matched the one sent.
  final bool verified;
  final String registrationNumber;
  final String? rcStatus;
  final String? vehicleClass;
  final String? bodyType;
  final String? fuelType;
  final String? makerModel;
  final String? ownerName;

  /// RC card number; the RC is identified by the registration number, so it
  /// falls back to that when the backend sends no separate card number.
  final String? registrationCardNumber;
  final String? insurancePolicyNumber;
  final DateTime? fitnessValidUntil;
  final DateTime? insuranceValidUntil;
  final DateTime? pollutionValidUntil;
  final String? pollutionCertificateNumber;

  static String? _text(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty || text == 'null' ? null : text;
  }

  static DateTime? _date(dynamic value) =>
      DateTime.tryParse(_text(value) ?? '');

  /// Maps searched for RC fields: the response itself, then the nested
  /// objects a Surepass result can come wrapped in.
  static List<Map<String, dynamic>> _sources(Map<String, dynamic> data) {
    final sources = [data];
    for (var i = 0; i < sources.length && sources.length < 8; i++) {
      for (final key in const [
        'rc',
        'rcDetails',
        'rc_details',
        'details',
        'result',
        'surepass',
        'raw',
        'data',
      ]) {
        final value = sources[i][key];
        if (value is Map) sources.add(Map<String, dynamic>.from(value));
      }
    }
    return sources;
  }

  /// First non-empty value under any of [keys] (camelCase as the backend
  /// documents it, snake_case as Surepass returns it).
  static dynamic _pick(List<Map<String, dynamic>> sources, List<String> keys) {
    for (final source in sources) {
      for (final key in keys) {
        if (_text(source[key]) != null) return source[key];
      }
    }
    return null;
  }

  factory RcVerification.fromData(Map<String, dynamic> data) {
    final sources = _sources(data);
    final insurance = _pick(sources, const ['insurance']);
    if (insurance is Map) {
      sources.add(Map<String, dynamic>.from(insurance));
    }
    String? text(List<String> keys) => _text(_pick(sources, keys));
    final registrationNumber =
        text(const ['registrationNumber', 'rc_number', 'rcNumber']) ?? '';
    final rcStatus = text(const ['rcStatus', 'rc_status', 'status_as_on']);
    final verifiedFlag = _pick(sources, const ['verified', 'isVerified']);
    return RcVerification(
      // An explicit flag wins; otherwise an ACTIVE RC counts as verified.
      verified: verifiedFlag == null
          ? rcStatus?.toUpperCase() == 'ACTIVE' && registrationNumber.isNotEmpty
          : verifiedFlag == true || verifiedFlag.toString() == 'true',
      registrationNumber: registrationNumber,
      registrationCardNumber:
          text(const [
            'registrationCardNumber',
            'registration_card_number',
            'rcCardNumber',
          ]) ??
          (registrationNumber.isEmpty ? null : registrationNumber),
      insurancePolicyNumber: text(const [
        'insurancePolicyNumber',
        'insurance_policy_number',
        'insurancePolicyNo',
        'policyNumber',
        'policy_number',
        'policyNo',
      ]),
      rcStatus: rcStatus,
      vehicleClass: text(const [
        'vehicleClass',
        'vehicle_category_description',
        'vehicle_category',
      ]),
      bodyType: text(const ['bodyType', 'body_type']),
      fuelType: text(const ['fuelType', 'fuel_type']),
      makerModel: text(const ['makerModel', 'maker_model']),
      ownerName: text(const ['ownerName', 'owner_name']),
      fitnessValidUntil: _date(
        _pick(sources, const ['fitnessValidUntil', 'fit_up_to']),
      ),
      insuranceValidUntil: _date(
        _pick(sources, const [
          'insuranceValidUntil',
          'insurance_upto',
          'validUntil',
        ]),
      ),
      pollutionCertificateNumber: text(const [
        'pollutionCertificateNumber',
        'pucc_number',
        'pucNumber',
      ]),
      pollutionValidUntil: _date(
        _pick(sources, const ['pollutionValidUntil', 'pucc_upto']),
      ),
    );
  }
}

class VehicleProvider extends ChangeNotifier {
  VehicleProvider({ApiService? apiService})
    : _apiService = apiService ?? ApiService() {
    AppPreferences.sessionEnded.addListener(_reset);
  }

  /// Forgets the signed-out account, so the next one starts empty.
  /// Vehicle, fuel and body types are the same for everyone and stay.
  void _reset() {
    _vehicles = const [];
    _expiring = const [];
    _documents = const {};
    _addedVehicle = const {};
    _rcVerification = null;
    _rcError = null;
    _isVerifyingRc = false;
    _isLoading = false;
    _isSubmitting = false;
    _errorMessage = null;
    notifyListeners();
  }

  @override
  void dispose() {
    AppPreferences.sessionEnded.removeListener(_reset);
    super.dispose();
  }

  final ApiService _apiService;
  List<Map<String, dynamic>> fuelTypes = const [];
  List<Map<String, dynamic>> bodyTypes = const [];
  bool isLoadingTypes = false;
  String? typesError;

  String typeName(Map<String, dynamic> item) =>
      (item['name'] ?? item['label'] ?? item['code'] ?? '').toString();

  Future<void> loadTypes() async {
    if (isLoadingTypes) return;
    isLoadingTypes = true;
    typesError = null;
    notifyListeners();
    try {
      final results = await Future.wait([
        _loadTypeList(ApiEndpoints.fuelTypes, 'fuelTypes'),
        _loadTypeList(ApiEndpoints.bodyTypes, 'bodyTypes'),
      ]);
      if (results[0] != null) fuelTypes = results[0]!;
      if (results[1] != null) bodyTypes = results[1]!;
    } catch (error) {
      typesError = error is ApiException
          ? error.message
          : 'Unable to load vehicle types';
    } finally {
      isLoadingTypes = false;
      notifyListeners();
    }
  }

  Future<List<Map<String, dynamic>>?> _loadTypeList(
    String endpoint,
    String collectionKey,
  ) async {
    try {
      final response = await _apiService.get(endpoint, requiresAuth: true);
      return _asList(_data(response), collectionKey: collectionKey)
          .where((item) => item['isActive'] != false)
          .where((item) => typeName(item).trim().isNotEmpty)
          .toList();
    } catch (error) {
      typesError = error is ApiException
          ? error.message
          : 'Unable to load vehicle types';
      return null;
    }
  }

  Future<void> loadSelectedType(String name, {required bool fuel}) async {
    final items = fuel ? fuelTypes : bodyTypes;
    final matches = items.where((item) => typeName(item) == name);
    if (matches.isEmpty || matches.first['id'] == null) return;
    try {
      final id = matches.first['id'].toString();
      await _apiService.get(
        fuel ? ApiEndpoints.fuelType(id) : ApiEndpoints.bodyType(id),
        requiresAuth: true,
      );
      typesError = null;
    } catch (error) {
      typesError = error is ApiException
          ? error.message
          : 'Unable to load selected vehicle type';
    }
    notifyListeners();
  }

  List<Map<String, dynamic>> _vehicles = const [];
  List<String> _vehicleClasses = const [];
  Map<String, String> _vehicleClassNames = const {};
  Map<String, int> _vehicleClassCapacities = const {};
  Map<String, List<String>> _vehicleClassLicenseTypes = const {};
  List<Map<String, dynamic>> _expiring = const [];
  Map<String, dynamic> _documents = const {};
  bool _isLoading = false;
  bool _isSubmitting = false;
  bool _isLoadingVehicleClasses = false;
  String? _errorMessage;

  List<Map<String, dynamic>> get vehicles => _vehicles;
  List<String> get vehicleClasses => _vehicleClasses;

  /// The name to show for a vehicle class code, e.g. "VAN001" -> "Mini
  /// Truck"; the value itself when the vehicle types have no name for it.
  String vehicleClassName(String code) => _vehicleClassNames[code] ?? code;

  /// The capacity (kg) set on a vehicle type (GET /vehicle-types), filled
  /// into Add Vehicle's capacity; null when the type has none.
  int? vehicleClassCapacity(String code) => _vehicleClassCapacities[code];

  /// The licence types a vehicle type accepts (`licenseTypes`, e.g. Car:
  /// LMV, LMV-NT, LMV-TR); empty when the type lists none.
  List<String> vehicleClassLicenseTypes(String code) =>
      _vehicleClassLicenseTypes[code] ?? const [];

  /// Every licence type any vehicle type accepts, offered when the driver
  /// picks the classes on their licence in KYC.
  List<String> get allLicenseTypes =>
      {for (final types in _vehicleClassLicenseTypes.values) ...types}.toList();

  /// The type's capacity in kg, whichever name the backend uses.
  static int? _capacityOf(Map<String, dynamic> type) {
    for (final key in const [
      'capacityKg',
      'capacity_kg',
      'maxCapacityKg',
      'maxCapacity',
      'capacity',
      'loadCapacityKg',
      'loadCapacity',
      'payloadKg',
      'maxPayloadKg',
      'maxLoadKg',
      'maxWeightKg',
    ]) {
      final value = type[key];
      final number = value is num
          ? value
          : num.tryParse(value?.toString().trim() ?? '');
      if (number != null && number > 0) return number.round();
    }
    return null;
  }

  /// Whether a vehicle class (code or name) is Eicher 14ft / Truck 17–19ft.
  bool isLargeTruckClass(String vehicleClass, {num? capacityKg}) =>
      VehicleCapability.isLargeTruck(
        labels: [vehicleClass, vehicleClassName(vehicleClass)],
        capacityKg: capacityKg ?? vehicleClassCapacity(vehicleClass),
      );

  /// The most any of the driver's vehicles carries, in kg; null unknown.
  num? get largestCapacityKg {
    num? largest;
    for (final vehicle in _vehicles) {
      final capacity = num.tryParse('${vehicle['capacityKg'] ?? ''}');
      if (capacity != null && (largest == null || capacity > largest)) {
        largest = capacity;
      }
    }
    return largest;
  }

  /// The server marks every one of the driver's vehicles as not (yet)
  /// verified, so no job may be taken. Unknown (no vehicles loaded, or no
  /// verification fields) doesn't block.
  bool get awaitingVehicleVerification =>
      _vehicles.isNotEmpty && _vehicles.every(isAwaitingVerification);

  /// Nothing on [vehicle] says it is verified, and something says it isn't.
  static bool isAwaitingVerification(Map<String, dynamic> vehicle) {
    var notVerified = false;
    for (final key in const ['rcVerified', 'isVerified', 'verified']) {
      final value = vehicle[key]?.toString().trim().toLowerCase();
      if (value == 'true') return false;
      if (value == 'false') notVerified = true;
    }
    for (final key in const ['rcVerificationStatus', 'verificationStatus']) {
      final value = vehicle[key]?.toString().trim().toLowerCase() ?? '';
      if (value.isEmpty) continue;
      if (const {'verified', 'approved', 'active', 'success'}.contains(value)) {
        return false;
      }
      notVerified = true;
    }
    return notVerified;
  }

  /// Whether the driver has a usable (not expired, inactive or under review)
  /// Eicher 14ft / Truck 17–19ft. Gates Capacity Share (DA-14).
  bool get hasLargeTruck => _vehicles.any((vehicle) {
    if (!const {
      VehicleExpiryState.active,
      VehicleExpiryState.expiring,
    }.contains(VehicleExpiry.of(vehicle).state)) {
      return false;
    }
    final vehicleClass = vehicle['vehicleClass']?.toString() ?? '';
    final capacity = vehicle['capacityKg'];
    return isLargeTruckClass(
      vehicleClass,
      capacityKg: capacity is num
          ? capacity
          : num.tryParse(capacity?.toString() ?? ''),
    );
  });

  /// DA-01: the Job Board radius for the driver's usable vehicles (the
  /// widest of them), or null when none is recognised.
  int? get autoRadiusKm {
    int? best;
    for (final vehicle in _vehicles) {
      if (!const {
        VehicleExpiryState.active,
        VehicleExpiryState.expiring,
      }.contains(VehicleExpiry.of(vehicle).state)) {
        continue;
      }
      final code = vehicle['vehicleClass']?.toString() ?? '';
      final capacity = num.tryParse('${vehicle['capacityKg'] ?? ''}');
      final km = VehicleCapability.autoRadiusKm(
        labels: [code, vehicleClassName(code)],
        capacityKg: capacity ?? vehicleClassCapacity(code),
      );
      if (km != null && (best == null || km > best)) best = km;
    }
    return best;
  }

  List<Map<String, dynamic>> get expiring => _expiring;
  Map<String, dynamic> get documents => _documents;
  bool get isLoading => _isLoading;
  bool get isSubmitting => _isSubmitting;
  bool get isLoadingVehicleClasses => _isLoadingVehicleClasses;
  String? get errorMessage => _errorMessage;

  RcVerification? _rcVerification;
  bool _isVerifyingRc = false;
  String? _rcError;

  RcVerification? get rcVerification => _rcVerification;
  bool get isVerifyingRc => _isVerifyingRc;

  /// Translation key for the last failed RC lookup.
  String? get rcError => _rcError;

  static String _rcErrorKey(int statusCode) => switch (statusCode) {
    // No usable result, or the returned number did not match.
    400 || 404 || 422 => 'rc_verify_not_found',
    503 => 'rc_verify_unavailable',
    _ => 'rc_verify_failed',
  };

  /// Looks the registration number up with Surepass via the backend.
  Future<RcVerification?> verifyRc(String registrationNumber) async {
    if (_isVerifyingRc) return null;
    _isVerifyingRc = true;
    _rcError = null;
    _rcVerification = null;
    notifyListeners();
    try {
      final response = await _apiService.post(ApiEndpoints.verifyVehicleRc, {
        'registrationNumber': registrationNumber,
      }, requiresAuth: true);
      final data = _data(response);
      if (response is! Map || response['status'] == false || data is! Map) {
        throw ApiException(statusCode: 400, message: 'rc_verify_not_found');
      }
      return _rcVerification = RcVerification.fromData(
        Map<String, dynamic>.from(data),
      );
    } on ApiException catch (error) {
      _rcError = _rcErrorKey(error.statusCode);
      return null;
    } catch (_) {
      _rcError = 'rc_verify_failed';
      return null;
    } finally {
      _isVerifyingRc = false;
      notifyListeners();
    }
  }

  /// The result belongs to one number; editing the number drops it.
  void clearRcVerification() {
    if (_rcVerification == null && _rcError == null) return;
    _rcVerification = null;
    _rcError = null;
    notifyListeners();
  }

  Future<void> loadVehicles() async {
    _setLoading(true);
    final session = AppPreferences.sessionEnded.value;
    try {
      final responses = await Future.wait([
        _apiService.get(ApiEndpoints.vehicles, requiresAuth: true),
        _apiService.get(ApiEndpoints.expiringVehicles, requiresAuth: true),
      ]);
      // Logged out while loading: these are the old account's vehicles.
      if (session != AppPreferences.sessionEnded.value) return;
      _vehicles = _asList(_data(responses[0]));
      _expiring = _asList(_data(responses[1]));
      _errorMessage = null;
      // The background notification check reads this.
      unawaited(AppPreferences.setAwaitingVehicle(awaitingVehicleVerification));
      // 30 / 7 / 1-day reminders for the current expiry dates.
      unawaited(VehicleExpiryReminders.schedule(_vehicles));
    } on ApiException catch (error) {
      _errorMessage = error.message;
    } catch (_) {
      _errorMessage = 'Unable to load vehicles';
    } finally {
      _setLoading(false);
    }
  }

  Future<void> loadVehicleClasses() async {
    if (_isLoadingVehicleClasses) return;
    _isLoadingVehicleClasses = true;
    notifyListeners();
    try {
      final response = await _apiService.get(
        ApiEndpoints.vehicleTypes,
        requiresAuth: true,
      );
      final types = _asList(_data(response), collectionKey: 'vehicleTypes');
      _setVehicleClasses(types);
      _errorMessage = null;
    } on ApiException catch (error) {
      _errorMessage = error.message;
    } catch (_) {
      _errorMessage = 'Unable to load vehicle classes';
    } finally {
      _isLoadingVehicleClasses = false;
      notifyListeners();
    }
  }

  /// GET /vehicles/:id — the saved vehicle, to fill Edit Vehicle; null when
  /// the request fails (the list's copy is used instead).
  Future<Map<String, dynamic>?> loadVehicle(String vehicleId) async {
    try {
      final response = await _apiService.get(
        ApiEndpoints.vehicle(vehicleId),
        requiresAuth: true,
      );
      final data = _asMap(_data(response));
      final vehicle = data['vehicle'] is Map ? _asMap(data['vehicle']) : data;
      return vehicle.isEmpty ? null : vehicle;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> loadDocuments(String vehicleId) async {
    try {
      final response = await _apiService.get(
        ApiEndpoints.vehicleDocuments(vehicleId),
        requiresAuth: true,
      );
      _documents = _asDocumentMap(_data(response));
      _errorMessage = null;
    } on ApiException catch (error) {
      _errorMessage = error.message;
    } finally {
      notifyListeners();
    }
    return _documents;
  }

  /// The vehicle POST /vehicles returned (with its rcVerified and
  /// rcVerificationStatus), for the submitted screen.
  Map<String, dynamic> _addedVehicle = const {};
  Map<String, dynamic> get addedVehicle => _addedVehicle;

  Future<bool> addVehicle({
    required Map<String, String> fields,
    required Map<String, String> files,
  }) {
    _addedVehicle = const {};
    return _submit(() async {
      final response = await _apiService.multipartPost(
        ApiEndpoints.vehicles,
        requiresAuth: true,
        fields: fields,
        files: files,
      );
      final data = _asMap(_data(response));
      _addedVehicle = data['vehicle'] is Map ? _asMap(data['vehicle']) : data;
      return response;
    });
  }

  Future<bool> updateVehicle({
    required String vehicleId,
    required Map<String, String> fields,
    required Map<String, String> files,
  }) => _submit(
    () => _apiService.multipartPatch(
      ApiEndpoints.vehicle(vehicleId),
      requiresAuth: true,
      fields: fields,
      files: files,
    ),
  );

  Future<bool> replaceDocument({
    required String vehicleId,
    required String documentType,
    required String expiryDate,
    required String filePath,
  }) => _submit(
    () => _apiService.multipartPost(
      ApiEndpoints.vehicleDocuments(vehicleId),
      requiresAuth: true,
      fields: {'documentType': documentType, 'expiryDate': expiryDate},
      files: {'file': filePath},
    ),
  );

  Future<bool> deleteVehicle(String vehicleId) => _submit(
    () =>
        _apiService.delete(ApiEndpoints.vehicle(vehicleId), requiresAuth: true),
  );

  Future<bool> _submit(Future<dynamic> Function() request) async {
    _isSubmitting = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final response = await request();
      if (response is Map && response['status'] == false) {
        throw ApiException(
          statusCode: response['statusCode'] as int? ?? 0,
          message: response['message']?.toString() ?? 'Request failed',
        );
      }
      return true;
    } on ApiException catch (error) {
      _errorMessage = error.message;
      return false;
    } catch (_) {
      _errorMessage = 'Unable to complete the request';
      return false;
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  dynamic _data(dynamic response) => response is Map ? response['data'] : null;

  Map<String, dynamic> _asMap(dynamic value) => value is Map
      ? Map<String, dynamic>.from(value)
      : const <String, dynamic>{};

  Map<String, dynamic> _asDocumentMap(dynamic value) {
    final root = _asMap(value);
    final source = value is List
        ? value
        : root['documents'] is List
        ? root['documents'] as List
        : root['items'] is List
        ? root['items'] as List
        : const [];
    if (source.isEmpty) return root;

    final normalized = <String, dynamic>{...root};
    for (final item in source.whereType<Map>()) {
      final document = Map<String, dynamic>.from(item);
      final type =
          (document['documentType'] ?? document['type'] ?? document['name'])
              ?.toString()
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z0-9]'), '');
      final key = switch (type) {
        'registrationcard' || 'rc' => 'registrationCardFile',
        'permit' => 'permitFile',
        'puc' || 'pollutioncertificate' => 'pucFile',
        _ => null,
      };
      if (key != null) normalized[key] = document;
    }
    return normalized;
  }

  List<Map<String, dynamic>> _asList(dynamic value, {String? collectionKey}) {
    final source = value is List
        ? value
        : value is Map && collectionKey != null && value[collectionKey] is List
        ? value[collectionKey] as List
        : value is Map && value['items'] is List
        ? value['items'] as List
        : value is Map && value['vehicles'] is List
        ? value['vehicles'] as List
        : const [];
    return source
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  void _setVehicleClasses(List<Map<String, dynamic>> vehicles) {
    // The code is what a vehicle saves as its class; the name is shown.
    final names = <String, String>{};
    final capacities = <String, int>{};
    final licenseTypes = <String, List<String>>{};
    for (final vehicle in vehicles) {
      if (vehicle['isActive'] == false) continue;
      final code =
          (vehicle['code'] ?? vehicle['vehicleClass'] ?? vehicle['name'] ?? '')
              .toString()
              .trim();
      if (code.isEmpty) continue;
      final name = vehicle['name']?.toString().trim() ?? '';
      names[code] = name.isEmpty ? code : name;
      if (_capacityOf(vehicle) case final capacity?) {
        capacities[code] = capacity;
      }
      final types = vehicle['licenseTypes'] ?? vehicle['licenceTypes'];
      if (types is List) {
        licenseTypes[code] = [
          for (final type in types)
            if (type?.toString().trim() case final text? when text.isNotEmpty)
              text,
        ];
      }
    }
    _vehicleClassNames = names;
    _vehicleClassCapacities = capacities;
    _vehicleClassLicenseTypes = licenseTypes;
    _vehicleClasses = names.keys.toList();
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }
}
