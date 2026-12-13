part of 'trip_components.dart';

class _TripStopRow extends StatelessWidget {
  const _TripStopRow({
    required this.color,
    required this.label,
    this.last = false,
  });

  final Color color;
  final String label;

  /// The drop; the pickup is joined to it.
  final bool last;

  @override
  Widget build(BuildContext context) => RouteRailRow(
    color: color,
    lineHeight: Fonts.sizeBold * 1.3,
    first: !last,
    last: last,
    child: AppLocalizedText(
      label,
      translate: false,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: Fonts.satoshiMedium,
        color: colorregulartext,
        fontSize: Fonts.sizeBold,
        height: 1.3,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
