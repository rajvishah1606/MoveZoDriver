part of 'trip_components.dart';

class _PickupWaitingCardState extends State<PickupWaitingCard> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// "03:12 Mins" since arrival ("1:05:30 Hrs" past an hour).
  String get _timeLabel {
    final at = widget.arrivedAt;
    if (at == null) return '—';
    final elapsed = DateTime.now().difference(at);
    final seconds = elapsed.isNegative ? 0 : elapsed.inSeconds;
    String two(int value) => value.toString().padLeft(2, '0');
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    return hours > 0
        ? '$hours:${two(minutes)}:${two(seconds % 60)} Hrs'
        : '${two(minutes)}:${two(seconds % 60)} Mins';
  }

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('pickup-waiting-time'),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      children: [
        Row(
          children: [
            Container(
              width: 30,
              height: 30,
              padding: EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: themed(0xFFF0F0FF),
                shape: BoxShape.circle,
              ),
              child: Image.asset(
                CommonImages.Clock_Circle,
                color: colorsecondary,
                width: 22,
                height: 22,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppLocalizedText(
                    'Waiting Time',
                    style: TextStyle(
                      fontFamily: Fonts.satoshiBold,
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w700,
                      color: colorregulartext,
                    ),
                  ),
                  AppLocalizedText(
                    'waiting_since_arrival'.tr(),
                    style: TextStyle(
                      fontFamily: Fonts.satoshiRegular,
                      fontSize: Fonts.sizeRegular,
                      color: colorRegularSubText,
                    ),
                  ),
                ],
              ),
            ),
            AppLocalizedText(
              _timeLabel,
              translate: false,
              style: TextStyle(
                fontFamily: Fonts.satoshiBold,
                fontSize: Fonts.sizeBold,
                color: colorsecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        if (widget.tripId?.isNotEmpty == true) ...[
          const Divider(height: 14),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 2),
            child: TripDetentionControl(
              tripId: widget.tripId!,
              reason: widget.detentionReason,
            ),
          ),
        ],
      ],
    ),
  );
}
