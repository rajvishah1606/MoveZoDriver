part of 'trip_components.dart';

class _TripProgress extends StatelessWidget {
  const _TripProgress({required this.currentStep});

  final int currentStep;

  static const labels = [
    'Booked',
    'Assigned',
    'In Transit',
    'Arrived',
    'Delivered',
  ];

  @override
  Widget build(BuildContext context) => Row(
    children: List.generate(labels.length * 2 - 1, (index) {
      if (index.isOdd) {
        final complete = index ~/ 2 < currentStep;
        return Expanded(
          child: Container(
            height: 1.5,
            color: complete ? colorsecondary : themed(0xFFD7D7D7),
          ),
        );
      }
      final step = index ~/ 2;
      final complete = step < currentStep;
      final active = step == currentStep;
      return SizedBox(
        width: 54,
        child: Column(
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: complete ? colorsecondary : colorSurface,
                shape: BoxShape.circle,
                border: Border.all(
                  color: complete || active
                      ? colorsecondary
                      : themed(0xFFBDBDBD),
                ),
              ),
              child: complete
                  ? const Icon(Icons.check, size: 9, color: Colors.white)
                  : active
                  ? Center(
                      child: Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: colorsecondary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    )
                  : null,
            ),
            const SizedBox(height: 4),
            // Two short lines rather than a cut-off word ("Assigne").
            AppLocalizedText(
              labels[step],
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: Fonts.satoshiRegular,
                color: colorRegularSubText,
                fontSize: Fonts.sizeCaption,
                height: 1.2,
              ),
            ),
          ],
        ),
      );
    }),
  );
}
