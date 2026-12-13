part of 'trip_components.dart';

/// "Address Change Request": the customer asked to change the drop address.
/// Hidden when there is no pending request.
class TripAddressChangeCard extends StatelessWidget {
  const TripAddressChangeCard({super.key, required this.offer});

  final TripOfferData offer;

  static final _orange = themed(0xFFFF8D28);

  @override
  Widget build(BuildContext context) {
    final request = offer.addressChangeRequest;
    if (request.isEmpty) return const SizedBox.shrink();
    return Container(
      key: const ValueKey('address-change-request'),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _orange.withValues(alpha: 0.15),
            ),
            child: Icon(Icons.warning_amber_rounded, color: _orange, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLocalizedText(
                  'Address Change Request',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: Fonts.satoshiBold,
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
                AppLocalizedText(
                  'Tap to review & Respond',
                  style: TextStyle(
                    fontFamily: Fonts.satoshiRegular,
                    fontSize: Fonts.sizeRegular,
                    color: colorRegularSubText,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: _orange,
            borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
            child: InkWell(
              borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
              onTap: () => _review(context, request),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: AppLocalizedText(
                  'Review',
                  style: TextStyle(
                    fontFamily: Fonts.satoshiBold,
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _review(BuildContext context, Map<String, dynamic> request) {
    final requested =
        (request['newAddress'] ??
                request['address'] ??
                request['requestedAddress'] ??
                _addressOf(request['newDrop']) ??
                '')
            .toString();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: colorSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(25, 0, 25, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppLocalizedText(
                'Address Change Request',
                style: TextStyle(
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
              const SizedBox(height: 12),
              AppLocalizedText(
                'Current drop',
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  color: colorRegularSubText,
                ),
              ),
              AppLocalizedText(
                offer.dropAddress,
                translate: false,
                style: TextStyle(color: colorregulartext),
              ),
              if (requested.isNotEmpty) ...[
                const SizedBox(height: 12),
                AppLocalizedText(
                  'Requested drop',
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    color: colorRegularSubText,
                  ),
                ),
                AppLocalizedText(
                  requested,
                  translate: false,
                  style: TextStyle(color: colorregulartext),
                ),
              ],
              const SizedBox(height: 20),
              TripPrimaryButton(
                label: 'Close',
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String? _addressOf(Object? value) =>
      value is Map ? value['address']?.toString() : null;
}
