part of 'trip_components.dart';

/// DA-14: the driver can set their own reminder before a scheduled pickup.
/// "Make Reminder of Trip / Add Now"; once set, "Reminder set ✓ 1:45 PM /
/// Edit".
class TripReminderCard extends StatefulWidget {
  const TripReminderCard({
    super.key,
    required this.scheduleLabel,
    this.tripId = '',
    this.pickupAt,
  });

  final String scheduleLabel;
  final String tripId;

  /// "Add now" shows only while the pickup is ahead.
  final DateTime? pickupAt;

  @override
  State<TripReminderCard> createState() => _TripReminderCardState();
}

class _TripReminderCardState extends State<TripReminderCard> {
  /// The reminder the driver set from here.
  DateTime? _setAt;

  Future<bool> _schedule(String tripId, DateTime at, DateTime pickup) async {
    final set = await TripReminderSheet._schedule(tripId, at, pickup);
    if (set && mounted) setState(() => _setAt = at);
    return set;
  }

  void _open() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: colorSurface,
    builder: (_) => TripReminderSheet(
      tripId: widget.tripId,
      pickupAt: widget.pickupAt!,
      schedule: _schedule,
    ),
  );

  /// "30 min", "1 h" or "1 h 15 min".
  static String _lead(Duration lead) {
    final minutes = lead.inMinutes;
    if (minutes < 60) return '$minutes min';
    final hours = minutes ~/ 60;
    return minutes % 60 == 0 ? '$hours h' : '$hours h ${minutes % 60} min';
  }

  @override
  Widget build(BuildContext context) {
    final pickup = widget.pickupAt;
    final ahead = pickup?.isAfter(DateTime.now()) ?? false;
    final setAt = _setAt;
    if (setAt != null && pickup != null) {
      final green = themed(0xFF18AE00);
      return Container(
        key: const ValueKey('trip-reminder-set'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: themed(0xFFE8F6EA),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: themed(0xFFB9E3C0)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppLocalizedText(
                    'reminder_set_title'.tr(
                      args: [TripOfferData.clockLabel(setAt)],
                    ),
                    translate: false,
                    style: TextStyle(
                      fontFamily: Fonts.satoshiBold,
                      color: green,
                      fontSize: Fonts.sizeRegular,
                    ),
                  ),
                  const SizedBox(height: 2),
                  AppLocalizedText(
                    'reminder_set_body'.tr(
                      args: [_lead(pickup.difference(setAt))],
                    ),
                    translate: false,
                    style: TextStyle(
                      fontFamily: Fonts.satoshiRegular,
                      color: colorRegularSubText,
                      fontSize: Fonts.sizeRegular - 1,
                    ),
                  ),
                ],
              ),
            ),
            if (ahead)
              InkWell(
                key: const ValueKey('trip-reminder-edit'),
                borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
                onTap: _open,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: AppLocalizedText(
                    'reminder_edit'.tr(),
                    translate: false,
                    style: TextStyle(
                      fontFamily: Fonts.satoshiBold,
                      color: colorsecondary,
                      fontSize: Fonts.sizeRegular,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: iconSurface,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: AppIcon(
                CommonImages.Clock_Circle,
                color: colorsecondary,
                size: 20,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLocalizedText(
                  'reminder_card_title'.tr(),
                  translate: false,
                  style: TextStyle(
                    fontFamily: Fonts.satoshiBold,
                    color: colorregulartext,
                    fontSize: Fonts.sizeRegular,
                  ),
                ),
                const SizedBox(height: 2),
                AppLocalizedText(
                  'reminder_card_body'.tr(),
                  translate: false,
                  style: TextStyle(
                    fontFamily: Fonts.satoshiRegular,
                    color: colorRegularSubText,
                    fontSize: Fonts.sizeRegular - 1,
                  ),
                ),
              ],
            ),
          ),
          if (ahead)
            SizedBox(
              height: 34,
              child: FilledButton(
                key: const ValueKey('trip-reminder-add'),
                onPressed: _open,
                style: FilledButton.styleFrom(
                  backgroundColor: colorsecondary,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      DesignMetrics.buttonRadius,
                    ),
                  ),
                ),
                child: AppLocalizedText(
                  'reminder_add_now'.tr(),
                  translate: false,
                  style: TextStyle(
                    fontFamily: Fonts.satoshiBold,
                    color: Colors.white,
                    fontSize: Fonts.sizeRegular,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Reminder time chips: 30 min, 1 h or 2 h before the pickup, or a time of
/// the driver's own, always after now and before the pickup.
class TripReminderSheet extends StatefulWidget {
  const TripReminderSheet({
    super.key,
    required this.tripId,
    required this.pickupAt,
    this.schedule = _schedule,
  });

  final String tripId;
  final DateTime pickupAt;

  /// Sets the notification; tests pass their own.
  final Future<bool> Function(String tripId, DateTime at, DateTime pickup)
  schedule;

  static Future<bool> _schedule(String tripId, DateTime at, DateTime pickup) =>
      ScheduledJobReminders.scheduleCustom(tripId, at, pickup);

  static const choices = [
    ('reminder_30_min', Duration(minutes: 30)),
    ('reminder_1_hour', Duration(hours: 1)),
    ('reminder_2_hours', Duration(hours: 2)),
  ];

  @override
  State<TripReminderSheet> createState() => _TripReminderSheetState();
}

class _TripReminderSheetState extends State<TripReminderSheet> {
  String? _message;
  bool _failed = false;
  bool _busy = false;

  Future<void> _choose(DateTime at) async {
    if (_busy) return;
    if (!ScheduledJobReminders.isValidCustomTime(at, widget.pickupAt)) {
      setState(() {
        _failed = true;
        _message = 'reminder_time_invalid'.tr();
      });
      return;
    }
    setState(() => _busy = true);
    final set = await widget.schedule(widget.tripId, at, widget.pickupAt);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = !set;
      _message = set
          ? 'reminder_set'.tr(args: [TripOfferData.clockLabel(at)])
          : 'reminder_failed'.tr();
    });
  }

  Future<void> _custom() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateUtils.dateOnly(now),
      lastDate: widget.pickupAt.toLocal(),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now),
    );
    if (time == null || !mounted) return;
    await _choose(
      DateTime(date.year, date.month, date.day, time.hour, time.minute),
    );
  }

  Widget _chip(String key, VoidCallback onTap) => ActionChip(
    key: ValueKey(key),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
    label: AppLocalizedText(key.tr()),
    onPressed: _busy ? null : onTap,
  );

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(25, 0, 25, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppLocalizedText(
            'reminder_choose'.tr(),
            style: TextStyle(
              fontSize: Fonts.sizeBold,
              fontWeight: FontWeight.w700,
              color: colorregulartext,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (key, before) in TripReminderSheet.choices)
                _chip(key, () => _choose(widget.pickupAt.subtract(before))),
              _chip('reminder_custom', _custom),
            ],
          ),
          if (_message != null) ...[
            const SizedBox(height: 12),
            AppLocalizedText(
              _message!,
              key: const ValueKey('trip-reminder-message'),
              style: TextStyle(
                fontSize: Fonts.sizeRegular,
                color: _failed ? error : colorGreen,
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
