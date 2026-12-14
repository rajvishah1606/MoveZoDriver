part of 'shifting_offer_countdown.dart';

class _ShiftingOfferCountdownState extends State<ShiftingOfferCountdown> {
  Timer? _timer;
  int _initial = 0;
  int get _remaining => widget.expiresAt == null
      ? 0
      : (widget.expiresAt!.difference(DateTime.now()).inMilliseconds / 1000)
            .ceil()
            .clamp(0, 86400);
  @override
  void initState() {
    super.initState();
    _initial = _remaining;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_remaining == 0) _timer?.cancel();
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final remaining = _remaining;
    final label = widget.expiresAt == null
        ? '—'
        : '${(remaining ~/ 60).toString().padLeft(2, '0')}:${(remaining % 60).toString().padLeft(2, '0')}';
    return Center(
      child: SizedBox(
        width: 160,
        height: 160,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 150,
              height: 150,
              child: CircularProgressIndicator(
                value: _initial == 0
                    ? 0
                    : (remaining / _initial).clamp(0.0, 1.0),
                strokeWidth: 8,
                strokeCap: StrokeCap.round,
                color: colorsecondary,
                backgroundColor: themed(0xFFD9D9D9),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppLocalizedText(
                  'Accept in',
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    color: colorRegularSubText,
                  ),
                ),
                const SizedBox(height: 4),
                AppLocalizedText(
                  label,
                  translate: false,
                  style: TextStyle(
                    fontSize: Fonts.sizeDisplay,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
