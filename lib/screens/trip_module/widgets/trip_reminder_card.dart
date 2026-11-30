part of 'trip_components.dart';

/// DA-14: the driver can set their own reminder before a scheduled pickup.
class TripReminderCard extends StatelessWidget {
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
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: colorAppBarButtonBorder),
    ),
    child: Row(
      children: [
        AppIcon(CommonImages.Clock_Circle, color: colorsecondary, size: 20),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLocalizedText(
                'Trip reminder',
                style: TextStyle(
                  fontFamily: Fonts.satoshiBold,
                  color: colorregulartext,
                  fontSize: Fonts.sizeRegular,
                ),
              ),
              AppLocalizedText(
                scheduleLabel,
                style: TextStyle(
                  fontFamily: Fonts.satoshiRegular,
                  color: colorRegularSubText,
                  fontSize: Fonts.sizeRegular,
                ),
              ),
            ],
          ),
        ),
        if (pickupAt?.isAfter(DateTime.now()) ?? false)
          InkWell(
            key: const ValueKey('trip-reminder-add'),
            borderRadius: BorderRadius.circular(5),
            onTap: () => showModalBottomSheet<void>(
              context: context,
              showDragHandle: true,
              backgroundColor: colorSurface,
              builder: (_) =>
                  TripReminderSheet(tripId: tripId, pickupAt: pickupAt!),
            ),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: AppLocalizedText(
                'Add now',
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
