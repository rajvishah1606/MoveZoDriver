import 'package:intl/intl.dart';

import '../../core/utils/indian_state_codes.dart';

/// Vehicle form rules. Each check returns a translation key (taking the
/// field label as `{}` where the message names the field), or null when valid.
abstract final class VehicleValidators {
  /// Heaviest payload accepted, in kg (a large multi-axle truck).
  static const maxCapacityKg = 50000;

  /// Uppercase with spaces/hyphens removed: "mh 12-ab 1234" -> "MH12AB1234".
  static String normalizeRegistration(String value) =>
      value.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();

  /// A full plate's length (validation sheet FV-187).
  static const plateMinLength = 9;
  static const plateMaxLength = 11;

  /// Indian registration, 9-11 characters: state code + RTO code (1-2
  /// digits) + series (0-3 letters) + number (1-4 digits), e.g. MH12AB1234,
  /// GJ01A1234; or a Bharat series plate, e.g. 22BH1234AB.
  static String? registrationNumber(String value) {
    final registration = normalizeRegistration(value);
    if (registration.isEmpty) return 'required_field_message';
    if (RegExp(r'^[0-9]{2}BH[0-9]{4}[A-Z]{1,2}$').hasMatch(registration)) {
      return null;
    }
    final match = RegExp(
      r'^([A-Z]{2})[0-9]{1,2}[A-Z]{0,3}([0-9]{1,4})$',
    ).firstMatch(registration);
    if (match == null ||
        registration.length < plateMinLength ||
        registration.length > plateMaxLength) {
      return 'invalid_registration_number';
    }
    if (!indianStateCodes.contains(match.group(1))) {
      return 'invalid_registration_state';
    }
    // The number part is never all zeros.
    return int.parse(match.group(2)!) == 0
        ? 'invalid_registration_number'
        : null;
  }

  /// Digits only.
  static String normalizeCapacity(String value) =>
      value.replaceAll(RegExp(r'[^0-9]'), '');

  static String? capacityKg(String value) {
    final digits = normalizeCapacity(value);
    if (value.trim().isEmpty) return 'required_field_message';
    final capacity = int.tryParse(digits);
    return capacity == null || capacity < 1 || capacity > maxCapacityKg
        ? 'invalid_vehicle_capacity'
        : null;
  }

  /// Uppercase, trimmed, inner spaces collapsed.
  static String normalizeDocumentNumber(String value) =>
      value.trim().replaceAll(RegExp(r'\s+'), ' ').toUpperCase();

  /// RC, insurance policy and permit numbers vary by issuer, so only the
  /// characters and length are checked: letters and digits, with `/`, `-`,
  /// `.` or spaces between them, and at least one digit.
  static String? documentNumber(
    String value, {
    required int minLength,
    required int maxLength,
  }) {
    final number = normalizeDocumentNumber(value);
    if (number.isEmpty) return 'required_field_message';
    final compact = number.replaceAll(RegExp(r'[\s/.\-]'), '');
    if (compact.length < minLength ||
        number.length > maxLength ||
        !RegExp(r'^[A-Z0-9](?:[A-Z0-9/.\- ]*[A-Z0-9])?$').hasMatch(number) ||
        !RegExp(r'[0-9]').hasMatch(number)) {
      return 'invalid_document_number';
    }
    return null;
  }

  static String? registrationCardNumber(String value) =>
      documentNumber(value, minLength: 5, maxLength: 20);

  static String? insurancePolicyNumber(String value) =>
      documentNumber(value, minLength: 5, maxLength: 30);

  static String? permitNumber(String value) =>
      documentNumber(value, minLength: 5, maxLength: 25);

  static String? pucCertificateNumber(String value) =>
      documentNumber(value, minLength: 5, maxLength: 25);

  static DateTime? parseDate(String value) {
    try {
      return DateFormat('dd/MM/yyyy').parseStrict(value.trim());
    } on FormatException {
      return null;
    }
  }

  /// Longest validity each document is issued for, in years. Dates beyond it
  /// are almost always typos.
  static const insuranceMaxYears = 5;
  static const permitMaxYears = 5;
  static const pucMaxYears = 1;

  /// [allowExpired] keeps saved vehicles editable while a renewal is due.
  static String? expiryDate(
    String value, {
    required int maxYears,
    bool allowExpired = false,
    DateTime? now,
  }) {
    if (value.trim().isEmpty) return 'required_field_message';
    final date = parseDate(value);
    if (date == null) return 'invalid_vehicle_date';
    final today = DateTime.now();
    final day = now ?? DateTime(today.year, today.month, today.day);
    if (!allowExpired && !date.isAfter(day)) return 'vehicle_date_expired';
    // One extra day: documents often run to the same date N years on.
    final latest = DateTime(day.year + maxYears, day.month, day.day + 1);
    if (date.isAfter(latest)) return 'vehicle_date_too_far';
    return null;
  }

  static bool isExpired(String value, {DateTime? now}) {
    final date = parseDate(value);
    if (date == null) return false;
    final today = DateTime.now();
    return !date.isAfter(now ?? DateTime(today.year, today.month, today.day));
  }
}
