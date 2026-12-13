part of 'trip_components.dart';

class _TripActionTile extends StatelessWidget {
  const _TripActionTile({
    this.icon = '',
    this.iconData,
    super.key,
    required this.color,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.loading = false,
    this.height = 72,
  });
  final String icon;

  /// A material icon, used instead of the [icon] image.
  final IconData? iconData;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool loading;
  final double height;

  @override
  Widget build(BuildContext context) => Material(
    color: colorSurface,
    borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: loading ? null : onTap,
      // A minimum, so the tile grows with large system font sizes; the parent
      // row stretches every tile to the tallest one so they stay aligned.
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: height),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          child: Column(
            // Top-aligned so icons and titles start on the same line in every
            // tile, even when one title wraps to two lines.
            mainAxisAlignment: MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: loading
                    ? const Padding(
                        padding: EdgeInsets.all(7),
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : Padding(
                        padding: const EdgeInsets.all(3.0),
                        child: iconData != null
                            ? Icon(iconData, color: Colors.white, size: 17)
                            : Image.asset(
                                icon,
                                color: Colors.white,
                                height: 17,
                                width: 17,
                              ),
                      ),
              ),
              const SizedBox(height: 6),
              AppLocalizedText(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
              const SizedBox(height: 2),
              AppLocalizedText(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  color: colorRegularSubText,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
