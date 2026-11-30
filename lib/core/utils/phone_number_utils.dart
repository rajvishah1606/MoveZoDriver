class PhoneNumberUtils {
  PhoneNumberUtils._();

  static String localDigits(String value) {
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length == 12 && digits.startsWith('91')) {
      return digits.substring(2);
    }
    return digits;
  }

  /// An Indian mobile: 10 digits starting 6-9, not one repeated digit
  /// (so 12345, 1234567890 and 9999999999 are rejected).
  static bool isValidIndianMobile(String value) {
    final digits = localDigits(value);
    return RegExp(r'^[6-9][0-9]{9}$').hasMatch(digits) &&
        !RegExp(r'^(\d)\1{9}$').hasMatch(digits);
  }

  static String toApi(String value) => '+91${localDigits(value)}';

  /// "******3210": only the last 4 digits, for showing on screen. Empty for
  /// no number.
  static String masked(String value) {
    final digits = localDigits(value);
    if (digits.isEmpty) return '';
    final shown = digits.length > 4 ? digits.substring(digits.length - 4) : '';
    return '******$shown';
  }
}
