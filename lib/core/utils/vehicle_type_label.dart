import 'package:easy_localization/easy_localization.dart';

/// The vehicle type to show for a vehicle class code from the API:
/// `two_wheeler_scooter` → "Two Wheeler", `bicycle` → "Bicycle",
/// `truck_14ft` / `tata_ace` → "Truck". Matching logic keeps using the raw
/// code; this is for display only.
String vehicleTypeLabel(String code) {
  final key = vehicleTypeKey(code);
  if (key != null) return key.tr();
  final text = code.trim();
  if (text.isEmpty || text == '—') return text;
  // Unknown: "some_class" → "Some class".
  final words = text.replaceAll(RegExp(r'[_-]+'), ' ').trim();
  return words[0].toUpperCase() + words.substring(1);
}

/// The translation key for [code]'s type, or null when it is not known.
String? vehicleTypeKey(String code) {
  final text = code.trim().toLowerCase().replaceAll(RegExp(r'[_-]+'), ' ');
  if (text.isEmpty || text == '—') return null;
  // Bicycle before two-wheeler: "cycle" also appears in "motorcycle".
  if (RegExp(r'\b(bi ?cycle|cycle)\b').hasMatch(text)) {
    return 'vehicle_type_bicycle';
  }
  if (RegExp(
    r'two ?wheeler|\b2 ?w\b|scooter|bike|motor ?cycle|moped',
  ).hasMatch(text)) {
    return 'vehicle_type_two_wheeler';
  }
  if (RegExp(
    r'three ?wheeler|\b3 ?w\b|compact 3w|auto|rickshaw|tuk',
  ).hasMatch(text)) {
    return 'vehicle_type_three_wheeler';
  }
  if (RegExp(
    r'truck|tempo|pickup|pick up|lcv|hcv|mcv|tata|ace|eicher|dost|bolero|'
    r'container|trailer|tipper|\d+ ?ft\b|mini',
  ).hasMatch(text)) {
    return 'vehicle_type_truck';
  }
  return null;
}
