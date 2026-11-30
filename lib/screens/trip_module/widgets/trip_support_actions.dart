part of 'trip_components.dart';

/// SOS / ePOD row shown on every trip screen.
///
/// Each action works out of the box when [tripId] is given; pass a callback
/// only to override the default behaviour (e.g. shifting jobs).
class TripSupportActions extends StatelessWidget {
  const TripSupportActions({
    super.key,
    this.tripId,
    this.tripData = const {},
    this.showProof = false,
    this.onProofTap,
    this.onSosTap,
    this.onCancelTap,
    this.onShareTap,
    this.proofTitle = 'ePOD',
    this.proofLoading = false,
    this.proofCompleted = false,
    this.tileHeight = 84,
  });
  final String? tripId;
  final Map<String, dynamic> tripData;
  final bool showProof;

  final VoidCallback? onProofTap;
  final VoidCallback? onSosTap;

  /// Adds a Cancel the Job tile beside SOS (before pickup).
  final VoidCallback? onCancelTap;

  /// Adds a Share Tracking tile before SOS (in transit).
  final VoidCallback? onShareTap;
  final String proofTitle;
  final bool proofLoading;
  final bool proofCompleted;
  final double tileHeight;

  /// Emergency number dialled by the SOS action (India national helpline).
  static const emergencyNumber = '112';

  static void _snack(BuildContext context, String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: AppLocalizedText(text)));
  }

  Future<void> _sos(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const AppLocalizedText('SOS'),
        content: const AppLocalizedText('Call emergency services (112) now?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const AppLocalizedText('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: AppLocalizedText(
              'Call Now',
              style: TextStyle(color: themed(0xFFFF3F46)),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final launched = await launchUrl(Uri(scheme: 'tel', path: emergencyNumber));
    if (!launched && context.mounted) {
      _snack(context, 'SOS service unavailable');
    }
  }

  /// A second tap while the link is being made does nothing.
  static bool _sharingTracking = false;

  /// Shares the trip's live tracking link; without one (the server refused
  /// or couldn't be reached), the driver's current position instead.
  static Future<void> shareTracking(
    BuildContext context, {
    required String tripId,
    String orderId = '',
  }) async {
    if (_sharingTracking) return;
    _sharingTracking = true;
    try {
      final link = await TrackingShareService().createLink(tripId);
      if (!context.mounted) return;
      if (link == null) {
        await shareLiveLocation(context, orderId: orderId);
        return;
      }
      await SharePlus.instance.share(
        ShareParams(text: shareText(link, orderId: orderId)),
      );
    } catch (error) {
      debugPrint('[Tracking Share] not shared: $error');
      if (context.mounted) _snack(context, 'Unable to share tracking');
    } finally {
      _sharingTracking = false;
    }
  }

  /// The message sent with [link].
  static String shareText(String link, {String orderId = ''}) =>
      'Track my MoveZo delivery${orderId.isEmpty ? '' : ' $orderId'}: $link';

  /// Shares a Google Maps link to the driver's current position.
  static Future<void> shareLiveLocation(
    BuildContext context, {
    String orderId = '',
  }) async {
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: partnerLocationSettings(),
      ).timeout(const Duration(seconds: 10));
      final link =
          'https://www.google.com/maps/search/?api=1&query='
          '${position.latitude},${position.longitude}';
      await SharePlus.instance.share(
        ShareParams(text: shareText(link, orderId: orderId)),
      );
    } catch (_) {
      if (context.mounted) _snack(context, 'Unable to get your location');
    }
  }

  Future<void> _epod(BuildContext context) async {
    final id = tripId;
    if (id == null || id.isEmpty) {
      _snack(context, 'Unable to load ePOD');
      return;
    }
    // Start the request from the tap handler, not from the sheet's build:
    // the provider notifies listeners synchronously when a request starts.
    final request = context.read<TripProvider>().loadEpodSummary(id);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: colorSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => _EpodSheet(tripId: id, request: request),
    );
  }

  @override
  Widget build(BuildContext context) => onCancelTap == null
      ? !showProof
            ? _row(context)
            // Under way: no cancelling, but support can be called.
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _row(context),
                  const SizedBox(height: 12),
                  const CallSupportButton(),
                ],
              )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TripActionTile(
              key: const ValueKey('cancel-job-button'),
              iconData: Icons.close_rounded,
              color: themed(0xFFC62828),
              title: 'cancel_job_button'.tr(),
              height: tileHeight,
              subtitle: 'Before pickup',
              onTap: onCancelTap,
            ),
            // Room between the two, so one isn't tapped for the other.
            const SizedBox(height: sosGap),
            _row(context),
          ],
        );

  /// The space between Cancel and SOS.
  static const sosGap = 28.0;

  Widget _row(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onShareTap != null) ...[
          Expanded(
            child: _TripActionTile(
              icon: CommonImages.share,
              color: themed(0xFF1648FF),
              title: 'Share Tracking',
              height: tileHeight,
              subtitle: 'Share Live Location',
              onTap: onShareTap,
            ),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: _TripActionTile(
            icon: CommonImages.SOS,
            color: themed(0xFFFF3F46),
            title: 'SOS',
            height: tileHeight,
            subtitle: 'Raise safety alert',
            onTap: onSosTap ?? () => _sos(context),
          ),
        ),
        if (showProof) ...[
          const SizedBox(width: 8),
          Expanded(
            child: _TripActionTile(
              icon: proofCompleted
                  ? CommonImages.arrow_Right_Up
                  : CommonImages.epod,
              color: themed(0xFF7957E8),
              title: proofTitle,
              height: tileHeight,
              subtitle: proofCompleted ? 'Proof uploaded' : 'Proof of delivery',
              onTap: onProofTap ?? () => _epod(context),
              loading: proofLoading,
            ),
          ),
        ],
      ],
    ),
  );
}

class _EpodSheet extends StatelessWidget {
  const _EpodSheet({required this.tripId, required this.request});
  final String tripId;
  final Future<bool> request;

  static String _label(Object? value) {
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty) return '—';
    final words = text.replaceAll(RegExp(r'[_-]+'), ' ').split(' ');
    return words
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final accent = themed(0xFF7957E8);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(25, 0, 25, 20),
        child: FutureBuilder<bool>(
          future: request,
          builder: (context, snapshot) {
            final header = Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Image.asset(CommonImages.epod, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppLocalizedText(
                        'ePOD',
                        style: TextStyle(
                          fontSize: Fonts.sizeBold,
                          fontWeight: FontWeight.w700,
                          color: colorregulartext,
                        ),
                      ),
                      AppLocalizedText(
                        'Proof of delivery',
                        style: TextStyle(
                          fontSize: Fonts.sizeRegular,
                          color: colorRegularSubText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );

            if (snapshot.connectionState != ConnectionState.done) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  header,
                  const SizedBox(
                    height: 120,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ],
              );
            }

            final provider = context.read<TripProvider>();
            final raw = provider.epodResult;
            final summary = raw['deliverySummary'] ?? raw['summary'] ?? raw;
            final data = summary is Map ? summary : const {};
            final loaded =
                snapshot.data == true &&
                (raw['tripId'] == null || '${raw['tripId']}' == tripId);
            final submitted =
                data['epodSubmitted'] == true || raw['epodSubmitted'] == true;
            final photos = data['photos'];
            final urls = photos is List
                ? photos
                      .map((p) => p is Map ? p['url']?.toString() ?? '' : '$p')
                      .where((url) => url.isNotEmpty)
                      .toList()
                : <String>[];

            final children = <Widget>[header, const SizedBox(height: 18)];
            if (!loaded) {
              children.add(
                _EpodNotice(
                  color: themed(0xFFFF3F46),
                  text: provider.errorMessage ?? 'Unable to load ePOD',
                ),
              );
            } else {
              children
                ..add(
                  _EpodRow(
                    label: 'ePOD Status',
                    value: _label(data['status'] ?? raw['status']),
                    valueColor: submitted ? colorStatusGreen : accent,
                  ),
                )
                ..add(
                  _EpodRow(
                    label: 'Trip Status',
                    value: _label(data['tripStatus'] ?? raw['tripStatus']),
                  ),
                );
              if (data['receiverName'] != null) {
                children.add(
                  _EpodRow(
                    label: 'Received By',
                    value: data['receiverName'].toString(),
                    translateValue: false,
                  ),
                );
              }
              if (!submitted) {
                children
                  ..add(const SizedBox(height: 14))
                  ..add(
                    _EpodNotice(
                      color: accent,
                      text: 'ePOD will be available after delivery',
                    ),
                  );
              }
              if (urls.isNotEmpty) {
                children
                  ..add(const SizedBox(height: 14))
                  ..add(TripMediaGallery(urls: urls));
              }
            }
            children
              ..add(const SizedBox(height: 20))
              ..add(
                TripPrimaryButton(
                  label: 'Close',
                  onPressed: () => Navigator.pop(context),
                ),
              );
            return SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _EpodRow extends StatelessWidget {
  const _EpodRow({
    required this.label,
    required this.value,
    this.valueColor,
    this.translateValue = true,
  });
  final String label;
  final String value;
  final Color? valueColor;
  final bool translateValue;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 12),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: colorborder.withAlpha(90))),
    ),
    child: Row(
      children: [
        Expanded(
          child: AppLocalizedText(
            label,
            style: TextStyle(
              fontSize: Fonts.sizeRegular,
              color: colorRegularSubText,
            ),
          ),
        ),
        AppLocalizedText(
          value,
          translate: translateValue,
          style: TextStyle(
            fontSize: Fonts.sizeRegular,
            fontWeight: FontWeight.w600,
            color: valueColor ?? colorregulartext,
          ),
        ),
      ],
    ),
  );
}

class _EpodNotice extends StatelessWidget {
  const _EpodNotice({required this.color, required this.text});
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color.withAlpha(25),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Row(
      children: [
        Icon(Icons.info_outline, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: AppLocalizedText(
            text,
            style: TextStyle(fontSize: Fonts.sizeRegular, color: color),
          ),
        ),
      ],
    ),
  );
}
