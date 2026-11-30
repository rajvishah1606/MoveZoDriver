part of 'trip_components.dart';

/// DA-19: the "Scheduled Job" pill on a scheduled request.
class TripScheduledBadge extends StatelessWidget {
  const TripScheduledBadge({super.key});

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('scheduled-badge'),
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: colorsecondary,
      borderRadius: BorderRadius.circular(5),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.calendar_month_rounded, size: 13, color: Colors.white),
        const SizedBox(width: 5),
        Flexible(
          child: AppLocalizedText(
            'scheduled_badge'.tr(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: Fonts.sizeRegular,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}

/// DA-19: the banner of a scheduled request, with the pickup date and time
/// slot read before accepting.
class TripScheduledSlotCard extends StatelessWidget {
  const TripScheduledSlotCard({super.key, required this.offer});

  final TripOfferData offer;

  /// The banner art is light in both themes, so its text stays dark.
  static const _ink = Color(0xFF171717);

  @override
  Widget build(BuildContext context) {
    final at = offer.scheduledAt;
    final date = at == null ? null : DateFormat('EEE, d MMM yyyy').format(at);
    final slot = offer.scheduledSlotLabel;
    return ClipRRect(
      key: const ValueKey('scheduled-slot-card'),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 104),
        decoration: const BoxDecoration(
          color: Color(0xFFCFE3FF),
          image: DecorationImage(
            image: AssetImage(CommonImages.newScheduleRequest),
            fit: BoxFit.cover,
            alignment: Alignment.centerLeft,
          ),
        ),
        padding: const EdgeInsets.fromLTRB(0, 7, 8, 7),
        child: Row(
          children: [
            // The calendar art.
            const Spacer(flex: 47),
            Expanded(
              flex: 53,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const TripScheduledBadge(),
                  const SizedBox(height: 6),
                  AppLocalizedText(
                    'scheduled_pickup_on'.tr(),
                    style: const TextStyle(
                      fontSize: Fonts.sizeRegular,
                      color: _ink,
                    ),
                  ),
                  AppLocalizedText(
                    date ?? 'Schedule to be confirmed',
                    key: const ValueKey('scheduled-slot-date'),
                    translate: date == null,
                    style: TextStyle(
                      fontFamily: Fonts.satoshiBold,
                      fontSize: Fonts.sizeBold + 3,
                      fontWeight: FontWeight.w800,
                      color: colorsecondary,
                    ),
                  ),
                  if (slot != null)
                    AppLocalizedText(
                      slot,
                      key: const ValueKey('scheduled-slot-time'),
                      translate: false,
                      style: const TextStyle(
                        fontFamily: Fonts.satoshiBold,
                        fontSize: Fonts.sizeBold,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Do you need any help?" under a scheduled request.
class TripHelpCard extends StatelessWidget {
  const TripHelpCard({super.key, required this.onConnect});

  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) => Material(
    color: colorSurface,
    borderRadius: BorderRadius.circular(10),
    child: InkWell(
      key: const ValueKey('trip-help-card'),
      borderRadius: BorderRadius.circular(10),
      onTap: onConnect,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: iconSurface,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.call_rounded, size: 17, color: colorsecondary),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppLocalizedText(
                    'help_card_title'.tr(),
                    style: TextStyle(
                      fontFamily: Fonts.satoshiBold,
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w700,
                      color: colorregulartext,
                    ),
                  ),
                  AppLocalizedText(
                    'help_card_subtitle'.tr(),
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular,
                      color: colorRegularSubText,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AppLocalizedText(
              'help_card_action'.tr(),
              style: TextStyle(
                fontSize: Fonts.sizeRegular,
                fontWeight: FontWeight.w700,
                color: colorsecondary,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// DA-09: gold accent for jobs from Flex 15-referred customers.
abstract final class Flex15Style {
  static Color get gold =>
      AppPalette.isDark ? const Color(0xFFF5C451) : const Color(0xFFB8860B);
  static Color get goldSurface => themed(0xFFFFF6D6);
  static const goldGradient = LinearGradient(
    colors: [Color(0xFFB8860B), Color(0xFFE0A800)],
  );
}

/// DA-09: the "⭐ Flex 15 Order" badge.
class TripFlex15Badge extends StatelessWidget {
  const TripFlex15Badge({super.key});

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('flex15-badge'),
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      gradient: Flex15Style.goldGradient,
      borderRadius: BorderRadius.circular(7),
    ),
    child: AppLocalizedText(
      'flex15_badge'.tr(),
      style: const TextStyle(
        color: Color(0xFF2A1A00),
        fontSize: Fonts.sizeRegular,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

/// DA-09: the fare block, framed in gold with the badge on Flex 15 jobs.
class TripOfferFare extends StatelessWidget {
  const TripOfferFare({super.key, required this.offer});

  final TripOfferData offer;

  /// The mini card's header on Flex 15 jobs (white text stays readable).
  static const flex15HeaderGradient = LinearGradient(
    colors: [Color(0xFF7A5A06), Color(0xFF8F6A07)],
  );

  @override
  Widget build(BuildContext context) {
    if (!offer.isFlex15) return Center(child: TripFareTotal(offer: offer));
    return Container(
      key: const ValueKey('flex15-fare'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: Flex15Style.goldSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Flex15Style.gold, width: 1.6),
      ),
      child: Column(
        children: [
          const TripFlex15Badge(),
          const SizedBox(height: 6),
          TripFareTotal(offer: offer),
        ],
      ),
    );
  }
}
