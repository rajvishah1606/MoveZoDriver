part of 'trip_components.dart';

class TripPageHeader extends StatelessWidget {
  const TripPageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.onBack,
    this.showMuteAction = false,
    this.showBack = true,
    this.onMute,
    this.onMenu,
  });

  /// Shows the menu button on the right.
  final VoidCallback? onMenu;

  /// Silences the request's ring.
  final VoidCallback? onMute;
  final String title;
  final String subtitle;
  final VoidCallback? onBack;
  final bool showMuteAction;

  /// Off during an accepted trip (see [TripFlowLock]): no back button.
  final bool showBack;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 60,
    child: Stack(
      alignment: Alignment.center,
      children: [
        if (showBack)
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: colorSurface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colorAppBarButtonBorder),
              ),
              child: IconButton(
                onPressed: onBack ?? () => Navigator.maybePop(context),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
            ),
          ),
        // Kept clear of the 32px buttons on both sides.
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppLocalizedText(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: Fonts.satoshiBlack,
                  fontSize: Fonts.sizeBold,
                  color: colorregulartext,
                  fontWeight: FontWeight.w600,
                ),
              ),
              // const SizedBox(height: 2),
              AppLocalizedText(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: Fonts.satoshiRegular,
                  fontSize: Fonts.sizeRegular,
                  color: colorRegularSubText,
                ),
              ),
            ],
          ),
        ),
        if (showMuteAction)
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: colorSurface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colorAppBarButtonBorder),
              ),
              child: InkWell(
                key: const ValueKey('trip-header-mute'),
                onTap: onMute,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Image.asset(CommonImages.Muted),
                ),
              ),
            ),
          ),
        if (onMenu != null)
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: colorAppBarButtonBorder),
              ),
              child: IconButton(
                key: const ValueKey('trip-header-menu'),
                onPressed: onMenu,
                padding: EdgeInsets.zero,
                icon: AppIcon(
                  CommonImages.menuLines,
                  size: 18,
                  color: themed(0xFF1C274C),
                  semanticLabel: 'upcoming_order_title'.tr(),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
