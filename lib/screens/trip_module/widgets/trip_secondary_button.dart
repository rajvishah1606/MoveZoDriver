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
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: 46,
    child: OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: colorregulartext,
        side: BorderSide(color: colorDashedBorder),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
        ),
        textStyle: TextStyle(
          fontFamily: Fonts.satoshiBold,
          fontFamilyFallback: Fonts.fallback,
          fontSize: Fonts.sizeBold,
          fontWeight: FontWeight.w700,
        ),
      ),
      child: AppLocalizedText(label),
    ),
  );
}
