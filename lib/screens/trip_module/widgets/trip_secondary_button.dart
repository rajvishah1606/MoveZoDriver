part of 'trip_components.dart';

class TripSecondaryButton extends StatelessWidget {
  const TripSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) =>
      MovezoOutlinedButton(label: label, onPressed: onPressed);
}
