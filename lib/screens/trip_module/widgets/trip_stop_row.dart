part of 'trip_components.dart';

class _TripStopRow extends StatelessWidget {
  const _TripStopRow({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      // From / To pin.
      AppIcon(CommonImages.Map_Point, size: 15, color: color),
      const SizedBox(width: 5),
      Expanded(
        child: AppLocalizedText(
          label,
          translate: false,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: Fonts.satoshiMedium,
            color: colorregulartext,
            fontSize: Fonts.sizeBold,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ],
  );
}
