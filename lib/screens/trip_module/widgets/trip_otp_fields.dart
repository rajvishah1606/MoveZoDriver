part of 'trip_components.dart';

class TripOtpFields extends StatefulWidget {
  const TripOtpFields({
    super.key,
    required this.length,
    required this.onChanged,
    this.hasError = false,
    this.success = false,
    this.enabled = true,
  });
  final int length;
  final ValueChanged<String> onChanged;

  /// DA-17: wrong OTP: red borders.
  final bool hasError;

  /// DA-17: OTP matched: green borders.
  final bool success;

  /// Off while locked or after success.
  final bool enabled;

  @override
  State<TripOtpFields> createState() => _TripOtpFieldsState();
}
