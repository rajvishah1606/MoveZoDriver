/// Add Vehicle: the vehicle type tree (step 3 category → step 4 sub-type),
/// which sub-types ask for a body type (step 5) and the fuels each allows
/// (step 6), from "MOVEZO — Add Vehicle Flow, Type Tree & Backend
/// Validations".
library;

enum VehicleCategory { twoWheeler, threeWheeler, truck }

enum VehicleFuel { petrol, diesel, cng, electric }

enum VehicleBody { open, closed }

/// One sub-type, e.g. "Truck 14ft · 3.5 t".
class VehicleSubType {
  const VehicleSubType({
    required this.key,
    required this.category,
    required this.labelKey,
    required this.fuels,
    required this.keywords,
    this.capacityKg,
  });

  /// Stable id, e.g. `truck_14ft`.
  final String key;
  final VehicleCategory category;

  /// Translation key of its name.
  final String labelKey;

  /// Step 6: the fuels this sub-type can run on.
  /// NOTE: the sheet's fuel matrix was not shared; this is a sensible
  /// default (no petrol/electric heavy trucks, no diesel/CNG two-wheelers).
  /// Change it here when the matrix is confirmed.
  final List<VehicleFuel> fuels;

  /// Words that find this sub-type among the backend vehicle types.
  final List<String> keywords;

  /// Payload in kg, from the tonnage in the tree (trucks).
  final int? capacityKg;

  /// Step 5 is asked only for Three Wheelers and Trucks.
  bool get needsBodyType => category != VehicleCategory.twoWheeler;
}

abstract final class AddVehicleTree {
  static const subTypes = <VehicleSubType>[
    VehicleSubType(
      key: 'scooter',
      category: VehicleCategory.twoWheeler,
      labelKey: 'vehicle_sub_scooter',
      fuels: [VehicleFuel.petrol, VehicleFuel.electric],
      keywords: ['scooter', 'scooty', 'moped'],
    ),
    VehicleSubType(
      key: 'bike',
      category: VehicleCategory.twoWheeler,
      labelKey: 'vehicle_sub_bike',
      fuels: [VehicleFuel.petrol, VehicleFuel.electric],
      keywords: ['bike', 'motorcycle', 'motor cycle', 'two wheeler', '2w'],
    ),
    VehicleSubType(
      key: 'three_wheeler',
      category: VehicleCategory.threeWheeler,
      labelKey: 'vehicle_sub_3w',
      fuels: [VehicleFuel.petrol, VehicleFuel.cng, VehicleFuel.electric],
      keywords: ['three wheeler', '3 wheeler', '3w', 'auto', 'loader'],
    ),
    VehicleSubType(
      key: 'compact_3w',
      category: VehicleCategory.threeWheeler,
      labelKey: 'vehicle_sub_compact_3w',
      fuels: [VehicleFuel.petrol, VehicleFuel.cng, VehicleFuel.electric],
      keywords: ['compact', 'mini 3w', 'e rickshaw', 'erickshaw', 'e-rickshaw'],
    ),
    VehicleSubType(
      key: 'truck_7ft',
      category: VehicleCategory.truck,
      labelKey: 'vehicle_sub_truck_7ft',
      fuels: [VehicleFuel.petrol, VehicleFuel.diesel, VehicleFuel.cng],
      keywords: ['7ft', '7 ft', 'ace'],
      capacityKg: 750,
    ),
    VehicleSubType(
      key: 'truck_8ft',
      category: VehicleCategory.truck,
      labelKey: 'vehicle_sub_truck_8ft',
      fuels: [VehicleFuel.petrol, VehicleFuel.diesel, VehicleFuel.cng],
      keywords: ['8ft', '8 ft', 'pickup'],
      capacityKg: 1700,
    ),
    VehicleSubType(
      key: 'truck_9ft',
      category: VehicleCategory.truck,
      labelKey: 'vehicle_sub_truck_9ft',
      fuels: [VehicleFuel.petrol, VehicleFuel.diesel, VehicleFuel.cng],
      keywords: ['9ft', '9 ft'],
      capacityKg: 1700,
    ),
    VehicleSubType(
      key: 'truck_14ft',
      category: VehicleCategory.truck,
      labelKey: 'vehicle_sub_truck_14ft',
      fuels: [VehicleFuel.diesel, VehicleFuel.cng],
      keywords: ['14ft', '14 ft', 'eicher'],
      capacityKg: 3500,
    ),
    VehicleSubType(
      key: 'truck_17ft',
      category: VehicleCategory.truck,
      labelKey: 'vehicle_sub_truck_17ft',
      fuels: [VehicleFuel.diesel],
      keywords: ['17ft', '17 ft', '17-19', '19ft'],
      capacityKg: 4500,
    ),
  ];

  static List<VehicleSubType> of(VehicleCategory category) =>
      subTypes.where((type) => type.category == category).toList();

  static String categoryLabel(VehicleCategory category) => switch (category) {
    VehicleCategory.twoWheeler => 'vehicle_cat_2w',
    VehicleCategory.threeWheeler => 'vehicle_cat_3w',
    VehicleCategory.truck => 'vehicle_cat_truck',
  };

  /// The value the API takes for `vehicleCategory`.
  static String apiCategory(VehicleCategory category) => switch (category) {
    VehicleCategory.twoWheeler => 'two_wheeler',
    VehicleCategory.threeWheeler => 'three_wheeler',
    VehicleCategory.truck => 'truck',
  };

  /// A `vehicleCategory` value from the API (or an older camelCase one).
  static VehicleCategory? categoryFromApi(String? value) =>
      switch (value?.replaceAll('_', '').toLowerCase()) {
        'twowheeler' => VehicleCategory.twoWheeler,
        'threewheeler' => VehicleCategory.threeWheeler,
        'truck' => VehicleCategory.truck,
        _ => null,
      };

  static String fuelLabel(VehicleFuel fuel) => switch (fuel) {
    VehicleFuel.petrol => 'vehicle_fuel_petrol',
    VehicleFuel.diesel => 'vehicle_fuel_diesel',
    VehicleFuel.cng => 'vehicle_fuel_cng',
    VehicleFuel.electric => 'vehicle_fuel_electric',
  };

  static String bodyLabel(VehicleBody body) =>
      body == VehicleBody.open ? 'vehicle_body_open' : 'vehicle_body_closed';

  static String _key(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// A fuel named by the RC or the backend ("PETROL/CNG" → CNG first, as
  /// the dual-fuel vehicle runs on it; "EV", "Battery" → electric).
  static VehicleFuel? fuelFrom(String? value) {
    final text = _key(value ?? '');
    if (text.isEmpty) return null;
    if (text.contains('cng')) return VehicleFuel.cng;
    if (text.contains('electric') ||
        text.contains('battery') ||
        text == 'ev' ||
        text.endsWith('ev')) {
      return VehicleFuel.electric;
    }
    if (text.contains('diesel')) return VehicleFuel.diesel;
    if (text.contains('petrol') || text.contains('gasoline')) {
      return VehicleFuel.petrol;
    }
    return null;
  }

  /// The category an RC's vehicle class points to, if clear.
  static VehicleCategory? categoryFromRc(String? rcClass) {
    final text = (rcClass ?? '').toLowerCase();
    if (text.isEmpty) return null;
    if (RegExp(r'goods|lgv|mgv|hgv|truck|carrier|lorry|tempo').hasMatch(text)) {
      return VehicleCategory.truck;
    }
    if (RegExp(r'3w|three|auto|rickshaw').hasMatch(text)) {
      return VehicleCategory.threeWheeler;
    }
    if (RegExp(r'2w|scooter|motor ?cycle|moped|two').hasMatch(text)) {
      return VehicleCategory.twoWheeler;
    }
    return null;
  }

  /// The sub-type an RC's vehicle class points to, when it names one.
  static VehicleSubType? subTypeFromRc(String? rcClass) {
    final text = (rcClass ?? '').toLowerCase();
    if (text.contains('scooter') || text.contains('moped')) {
      return subTypes.firstWhere((t) => t.key == 'scooter');
    }
    if (RegExp(r'motor ?cycle').hasMatch(text)) {
      return subTypes.firstWhere((t) => t.key == 'bike');
    }
    return null;
  }

  /// The sub-type a saved vehicle names: its stored key, else the one whose
  /// words best match its backend type (name and code).
  static VehicleSubType? subTypeFor({String? key, String? typeText}) {
    for (final type in subTypes) {
      if (type.key == key) return type;
    }
    // A longer stored key that names one, e.g. "two_wheeler_scooter": the
    // sub-type is its last part, so a match at the end wins, then the
    // longest one.
    final stored = _key(key ?? '');
    if (stored.isNotEmpty) {
      VehicleSubType? named;
      var bestScore = 0;
      for (final type in subTypes) {
        final typeKey = _key(type.key);
        if (!stored.contains(typeKey)) continue;
        final score = (stored.endsWith(typeKey) ? 1000 : 0) + typeKey.length;
        if (score > bestScore) {
          bestScore = score;
          named = type;
        }
      }
      if (named != null) return named;
    }
    final text = ' ${(typeText ?? '').toLowerCase()} ';
    if (text.trim().isEmpty) return null;
    final squashed = _key(text);
    VehicleSubType? best;
    var bestHits = 0;
    for (final type in subTypes) {
      final hits = type.keywords
          .where((word) => text.contains(word) || squashed.contains(_key(word)))
          .length;
      if (hits > bestHits) {
        bestHits = hits;
        best = type;
      }
    }
    return best;
  }

  static VehicleBody? bodyFrom(String? value) {
    final text = _key(value ?? '');
    if (text.isEmpty) return null;
    if (RegExp('closed|container|box|van').hasMatch(text)) {
      return VehicleBody.closed;
    }
    if (RegExp('open|flat|platform|deck').hasMatch(text)) {
      return VehicleBody.open;
    }
    return null;
  }

  /// The backend vehicle type for [subType] (and [fuel], when the backend
  /// splits types by fuel, e.g. "Bike Petrol" / "Bike EV"): its code, or
  /// null when none matches.
  static String? backendClass(
    VehicleSubType subType,
    VehicleFuel? fuel,
    Map<String, String> namesByCode,
  ) {
    String? best;
    var bestScore = 0;
    for (final MapEntry(key: code, value: name) in namesByCode.entries) {
      final text = ' ${name.toLowerCase()} ${code.toLowerCase()} ';
      final squashed = _key(text);
      final hits = subType.keywords
          .where((word) => text.contains(word) || squashed.contains(_key(word)))
          .length;
      if (hits == 0) continue;
      var score = hits * 10;
      final named = fuelFrom(name);
      if (fuel != null && named == fuel) score += 5;
      if (fuel != null && named != null && named != fuel) score -= 8;
      if (score > bestScore) {
        bestScore = score;
        best = code;
      }
    }
    return best;
  }

  /// The backend's own name for [fuel] (its fuel types list), else ours.
  static String backendName<T>(
    T value,
    Iterable<String> backendNames,
    String fallback,
    T? Function(String) parse,
  ) {
    for (final name in backendNames) {
      if (parse(name) == value) return name;
    }
    return fallback;
  }
}
