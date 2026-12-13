part of 'trip_components.dart';

/// Start / stop the server-timed waiting (detention) clock for [tripId]
/// (driver-trip-waiting-time-frontend.html).
///
/// - The timer starts only after the server confirms, counting from its
///   `startedAt`; once stopped it shows the server's `durationSeconds`.
/// - Buttons are disabled while a request is pending; on failure the previous
///   state stays and the server message is shown.
/// - The record is kept locally (no read API) so it survives reopening.
///
/// [card] wraps it in its own surface card (drop); otherwise it is a plain
/// row for embedding (inside [PickupWaitingCard]).
class TripDetentionControl extends StatefulWidget {
  const TripDetentionControl({
    super.key,
    required this.tripId,
    this.reason,
    this.card = false,
  });

  final String tripId;

  /// Optional context sent with "start", e.g. "Waiting at pickup".
  final String? reason;
  final bool card;

  @override
  State<TripDetentionControl> createState() => _TripDetentionControlState();
}

class _TripDetentionControlState extends State<TripDetentionControl> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<TripProvider>().loadDetention(widget.tripId);
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  /// Ticks the local display once a second while the clock is active; no
  /// timer updates are sent to the server.
  void _syncTicker(bool active) {
    if (active && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!active && _ticker != null) {
      _ticker!.cancel();
      _ticker = null;
    }
  }

  Future<void> _toggle(bool active) async {
    final provider = context.read<TripProvider>();
    final error = active
        ? await provider.stopDetention(widget.tripId)
        : await provider.startDetention(widget.tripId, reason: widget.reason);
    if (!mounted || error == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: AppLocalizedText(error, translate: false),
        action: SnackBarAction(
          label: 'Retry'.tr(),
          onPressed: () => _toggle(active),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TripProvider>();
    final record = provider.detention(widget.tripId);
    final busy = provider.isDetentionBusy(widget.tripId);
    final active = record?.isActive == true;
    _syncTicker(active);
    final elapsed = record?.elapsed();

    final String title;
    final String? time;
    if (active) {
      title = 'Waiting timer running';
      time = elapsed == null ? null : TripDetention.format(elapsed);
    } else if (record != null) {
      title = 'Waiting recorded';
      time = elapsed == null ? null : TripDetention.format(elapsed);
    } else {
      title = 'waiting_record_prompt'.tr();
      time = null;
    }

    final row = Row(
      key: ValueKey('trip-detention-${widget.tripId}'),
      children: [
        Icon(
          active ? Icons.timer_outlined : Icons.timer_off_outlined,
          size: 20,
          color: active ? colorsecondary : colorRegularSubText,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLocalizedText(
                title,
                style: TextStyle(
                  fontFamily: Fonts.satoshiRegular,
                  fontSize: Fonts.sizeRegular,
                  color: colorRegularSubText,
                ),
              ),
              if (time != null)
                AppLocalizedText(
                  time,
                  translate: false,
                  style: TextStyle(
                    fontFamily: Fonts.satoshiBold,
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w700,
                    color: active ? colorsecondary : colorregulartext,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: 36,
          child: active
              ? FilledButton(
                  key: const ValueKey('detention-stop'),
                  onPressed: busy ? null : () => _toggle(true),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFD64545),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        DesignMetrics.buttonRadius,
                      ),
                    ),
                  ),
                  child: _label('Stop waiting', busy, Colors.white),
                )
              : OutlinedButton(
                  key: const ValueKey('detention-start'),
                  onPressed: busy ? null : () => _toggle(false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colorsecondary,
                    side: BorderSide(color: colorsecondary),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        DesignMetrics.buttonRadius,
                      ),
                    ),
                  ),
                  child: _label('Start waiting', busy, colorsecondary),
                ),
        ),
      ],
    );

    if (!widget.card) return row;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(12),
      ),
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
          const SizedBox(height: 6),
          row,
        ],
      ),
    );
  }

  static Widget _label(String text, bool busy, Color color) => busy
      ? SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2, color: color),
        )
      : AppLocalizedText(
          text,
          style: TextStyle(
            fontFamily: Fonts.satoshiBold,
            fontWeight: FontWeight.w700,
            fontSize: Fonts.sizeRegular,
            color: color,
          ),
        );
}
