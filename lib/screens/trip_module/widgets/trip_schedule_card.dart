part of 'trip_components.dart';

class TripScheduleCard extends StatelessWidget {
  const TripScheduleCard({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: colorAppBarButtonBorder),
    ),
    child: Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: iconSurface,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            Icons.calendar_month_outlined,
            color: colorsecondary,
            size: 18,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLocalizedText(
                'Scheduled pickup',
                style: TextStyle(
                  fontFamily: Fonts.satoshiRegular,
                  color: colorRegularSubText,
                  fontSize: Fonts.sizeRegular,
                ),
              ),
              const SizedBox(height: 2),
              AppLocalizedText(
                label,
                style: TextStyle(
                  fontFamily: Fonts.satoshiBold,
                  color: colorregulartext,
                  fontSize: Fonts.sizeRegular,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
