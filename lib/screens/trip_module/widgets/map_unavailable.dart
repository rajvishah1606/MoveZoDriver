part of 'trip_components.dart';

class _MapUnavailable extends StatelessWidget {
  const _MapUnavailable();

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.map_outlined, color: themed(0xFF8B96A3), size: 34),
        SizedBox(height: 7),
        AppLocalizedText(
          'Route coordinates unavailable',
          style: TextStyle(
            color: themed(0xFF6F7780),
            fontSize: Fonts.sizeRegular,
          ),
        ),
      ],
    ),
  );
}
