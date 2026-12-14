part of 'trip_components.dart';

/// [MovezoPrimaryButton] as the trip screens use it: no arrow unless asked.
class TripPrimaryButton extends StatelessWidget {
  const TripPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.showArrow = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final bool showArrow;

  @override
  Widget build(BuildContext context) => MovezoPrimaryButton(
    label: label,
    onPressed: onPressed,
    loading: loading,
    icon: showArrow ? Icons.arrow_forward_rounded : null,
  );
}
