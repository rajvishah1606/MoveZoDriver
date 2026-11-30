/// Features limited to large trucks (Eicher 14ft and Truck 17–19ft):
/// Capacity Share (DA-04 / DA-14) and Labour on Add More Details (DA-13).
/// Every other vehicle class must not see them at all.
abstract final class VehicleCapability {
  /// Payload (kg) from which a vehicle type counts as a large truck when
  /// its name does not say "Eicher" or the body length. A 14ft Eicher
  /// carries about 4 t; the next size down (407 / 10ft) about 2.5 t.
  static const largeTruckMinCapacityKg = 4000;

  static final _largeTruckName = RegExp(
    r'eicher|\b(14|17|18|19)\s*(ft|feet|foot)\b|\b17\s*[-–to ]+\s*19\b',
    caseSensitive: false,
  );

  /// Whether a vehicle class is Eicher 14ft or Truck 17–19ft, given any of
  /// its labels (code, display name) and its capacity in kg.
  static bool isLargeTruck({
    Iterable<String?> labels = const [],
    num? capacityKg,
  }) {
    for (final label in labels) {
      if (label != null && _largeTruckName.hasMatch(label)) return true;
    }
    return capacityKg != null && capacityKg >= largeTruckMinCapacityKg;
  }

  /// DA-01: the Job Board radius for a vehicle class, from its labels (code,
  /// name) and capacity: Bicycle 3 km | 2W 5 | 3W 8 | Ace 15 | 14ft 25 |
  /// Truck 17-19ft and larger 60. Null when the class is not recognised.
  static int? autoRadiusKm({
    Iterable<String?> labels = const [],
    num? capacityKg,
  }) {
    final text = labels.whereType<String>().join(' ').toLowerCase();
    bool has(String pattern) => RegExp(pattern).hasMatch(text);
    if (has(r'\b(17|18|19|20|22|24|32)\s*(ft|feet|foot)\b') ||
        has(r'\b17\s*[-–to ]+\s*19\b') ||
        has(r'lorry|trailer|tipper|container|multi.?axle|hgv')) {
      return 60;
    }
    if (has(r'eicher|\b14\s*(ft|feet|foot)\b')) return 25;
    if (has(r'three.?wheeler|\b3\s*w|auto|rickshaw|e.?rick')) return 8;
    if (has(r'bi.?cycle|\bcycle\b') && !has(r'motor')) return 3;
    if (has(r'two.?wheeler|\b2\s*w|bike|scooter|motor.?cycle|moped')) {
      return 5;
    }
    if (has(
      r'\bace\b|mini.?truck|pickup|tempo|dost|bolero|carry|\b[6-9]\s*(ft|feet)\b|\b1[0-2]\s*(ft|feet)\b|\blcv\b',
    )) {
      return 15;
    }
    if (has(r'truck')) {
      return capacityKg != null && capacityKg >= largeTruckMinCapacityKg
          ? 25
          : 15;
    }
    if (capacityKg == null) return null;
    if (capacityKg >= 9000) return 60;
    if (capacityKg >= largeTruckMinCapacityKg) return 25;
    if (capacityKg >= 500) return 15;
    return null;
  }
}
