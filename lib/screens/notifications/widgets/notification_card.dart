import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import 'package:movezodriver/core/constants/color_constant.dart';
import 'package:movezodriver/core/constants/common_images.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/widgets/app_localized_text.dart';

import '../models/app_notification.dart';

/// A notification (Figma "Notification card"): a round icon beside the
/// category, title and message, the time with a dot while unread, and for
/// some a progress track underneath.
class NotificationCard extends StatelessWidget {
  const NotificationCard({
    super.key,
    required this.notification,
    required this.onTap,
  });

  final AppNotification notification;
  final VoidCallback onTap;

  static const _iconTile = 36.0;

  Color get _color => switch (notification.type) {
    NotificationType.shipment => themed(0xFF1648FF),
    NotificationType.wallet => themed(0xFF16A34A),
    NotificationType.promotion => themed(0xFFE8861A),
    NotificationType.update => themed(0xFF8B3DFF),
  };

  Color get _tint => switch (notification.type) {
    NotificationType.shipment => themed(0xFFEFF2FF),
    NotificationType.wallet => themed(0xFFE7F8EE),
    NotificationType.promotion => themed(0xFFFDF0E1),
    NotificationType.update => themed(0xFFEFE8FF),
  };

  Widget get _icon => switch (notification.type) {
    NotificationType.shipment => AppIcon(
      CommonImages.tabler_truck,
      size: 18,
      color: _color,
    ),
    NotificationType.wallet => AppIcon(
      CommonImages.wallet_balance,
      size: 18,
      color: _color,
    ),
    NotificationType.promotion => AppIcon(
      CommonImages.Sale,
      size: 18,
      color: _color,
    ),
    NotificationType.update => Icon(Icons.sync, size: 20, color: _color),
  };

  /// "09:41 AM" today, "26 Nov" before that; empty without a time.
  static String timeLabel(DateTime? at, {DateTime? now}) {
    if (at == null) return '';
    return DateUtils.isSameDay(at, now ?? DateTime.now())
        ? DateFormat('hh:mm a').format(at)
        : DateFormat('d MMM').format(at);
  }

  @override
  Widget build(BuildContext context) {
    final item = notification;
    final step = item.progressStep;
    final small = TextStyle(
      fontSize: Fonts.sizeCaption,
      color: colorRegularSubText,
    );
    return InkWell(
      key: ValueKey('notification-${item.id}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: _iconTile,
                  height: _iconTile,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _tint,
                    shape: BoxShape.circle,
                  ),
                  child: _icon,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: AppLocalizedText(
                              item.labelKey.tr(),
                              translate: false,
                              style: TextStyle(
                                fontSize: Fonts.sizeCaption,
                                fontWeight: FontWeight.w500,
                                color: _color,
                              ),
                            ),
                          ),
                          AppLocalizedText(
                            timeLabel(item.createdAt),
                            translate: false,
                            style: small,
                          ),
                          if (!item.isRead) ...[
                            const SizedBox(width: 5),
                            Container(
                              key: ValueKey('notification-unread-${item.id}'),
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                color: themed(0xFF1648FF),
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      AppLocalizedText(
                        item.title,
                        translate: false,
                        style: TextStyle(
                          fontSize: Fonts.sizeBold,
                          fontWeight: FontWeight.w700,
                          color: colorregulartext,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text.rich(
                        TextSpan(
                          text: item.message,
                          children: [
                            if (item.promoCode.isNotEmpty &&
                                !item.message.contains(item.promoCode))
                              TextSpan(
                                text: ' ${item.promoCode}',
                                style: TextStyle(
                                  color: _color,
                                  fontWeight: FontWeight.w700,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                          ],
                        ),
                        style: TextStyle(
                          fontSize: Fonts.sizeCaption,
                          height: 1.35,
                          color: colorRegularSubText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (step != null) ...[
              const SizedBox(height: 10),
              _NotificationProgress(step: step),
            ],
          ],
        ),
      ),
    );
  }
}

/// Four equal columns: a track filled to the middle of the reached step's
/// column, then a check circle and label per step.
class _NotificationProgress extends StatelessWidget {
  const _NotificationProgress({required this.step});

  final int step;

  static const _marker = 9.0;

  @override
  Widget build(BuildContext context) {
    const keys = AppNotification.progressStepKeys;
    final blue = themed(0xFF1648FF);
    final grey = themed(0xFFCECECE);
    return Column(
      children: [
        SizedBox(
          height: _marker,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final reached = step.clamp(0, keys.length - 1);
              final x = constraints.maxWidth * (reached + 0.5) / keys.length;
              return Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Container(height: 2.5, color: grey),
                  Container(width: x, height: 2.5, color: blue),
                  Positioned(
                    left: x - _marker / 2,
                    child: Container(
                      width: _marker,
                      height: _marker,
                      decoration: BoxDecoration(
                        color: blue,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 9),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (index, key) in keys.indexed)
              Expanded(
                child: Column(
                  children: [
                    Container(
                      width: 17,
                      height: 17,
                      decoration: BoxDecoration(
                        color: index <= step ? blue : null,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: index <= step ? blue : grey,
                          width: 1.2,
                        ),
                      ),
                      child: index <= step
                          ? const Icon(
                              Icons.check,
                              size: 11,
                              color: Colors.white,
                            )
                          : null,
                    ),
                    const SizedBox(height: 5),
                    AppLocalizedText(
                      key.tr(),
                      translate: false,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: Fonts.sizeCaption,
                        fontWeight: index <= step
                            ? FontWeight.w700
                            : FontWeight.w400,
                        color: index <= step
                            ? colorregulartext
                            : colorRegularSubText,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
