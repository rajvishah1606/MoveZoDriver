/// One address the driver has saved (home, office, warehouse...).
class SavedAddress {
  const SavedAddress({
    required this.id,
    required this.label,
    required this.line1,
    required this.city,
    required this.state,
    required this.pincode,
    this.line2 = '',
    this.isDefault = false,
  });

  final String id;
  final String label;
  final String line1;
  final String line2;
  final String city;
  final String state;
  final String pincode;
  final bool isDefault;

  /// "A501 Shivalik Shilp, Iskcon Temple, Ahmedabad, Gujarat 380015".
  String get fullAddress {
    final parts = [line1, line2, city, state].where((p) => p.trim().isNotEmpty);
    return '${parts.join(', ')} $pincode'.trim();
  }

  SavedAddress copyWith({bool? isDefault}) => SavedAddress(
    id: id,
    label: label,
    line1: line1,
    line2: line2,
    city: city,
    state: state,
    pincode: pincode,
    isDefault: isDefault ?? this.isDefault,
  );
}
