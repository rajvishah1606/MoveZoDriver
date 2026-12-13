import 'package:easy_localization/easy_localization.dart';
import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/color_constant.dart';
import '../../driver/provider/driver_socket_provider.dart';
import '../provider/trip_chat_provider.dart';
import '../widgets/trip_components.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import '../../../core/constants/design_metrics.dart';
part '../widgets/trip_chat_composer.dart';
part '../widgets/trip_chat_composer_state.dart';

class TripChatScreen extends StatelessWidget {
  const TripChatScreen({
    super.key,
    required this.tripId,
    this.orderId,
    this.title = 'Trip Chat',
  });
  final String tripId;

  /// The header: "Trip Chat", or "Movezo Support" from the support button.
  final String title;

  /// Order / booking reference shown under the title. Empty or '—' hides it.
  final String? orderId;

  @override
  Widget build(BuildContext context) {
    final order = orderId?.trim() ?? '';
    final showOrder = order.isNotEmpty && order != '—';
    return ChangeNotifierProvider(
      create: (_) {
        final live = context.read<DriverSocketProvider>();
        return TripChatProvider(live.chatSocket, tripId, connect: live.connect);
      },
      child: Scaffold(
        backgroundColor: colorbackground,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(25, 4, 25, 0),
                child: TripPageHeader(
                  title: title,
                  subtitle: showOrder ? 'chat_order_id'.tr(args: [order]) : '',
                ),
              ),
              Expanded(
                child: Consumer<TripChatProvider>(
                  builder: (context, chat, _) => Column(
                    children: [
                      if (chat.error != null)
                        _ChatNotice(
                          icon: Icons.wifi_off_rounded,
                          text: chat.error!,
                          color: themed(0xFFC62828),
                          background: themed(0xFFFDECEA),
                          onRetry: chat.join,
                        ),
                      if (chat.closed)
                        _ChatNotice(
                          icon: Icons.lock_outline_rounded,
                          text: 'This trip has ended. Chat is closed.',
                          color: colorRegularSubText,
                          background: themed(0xFFF1F1F3),
                        ),
                      Expanded(
                        child: chat.messages.isEmpty
                            ? const _EmptyChat()
                            : ListView.builder(
                                // Newest at the bottom, kept in view.
                                reverse: true,
                                padding: const EdgeInsets.fromLTRB(
                                  25,
                                  12,
                                  25,
                                  12,
                                ),
                                itemCount: chat.messages.length,
                                itemBuilder: (_, index) {
                                  final m =
                                      chat.messages[chat.messages.length -
                                          1 -
                                          index];
                                  return _ChatBubble(
                                    message: m,
                                    mine: chat.isMine(m),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              const TripChatComposer(),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.message, required this.mine});

  final Map<String, dynamic> message;
  final bool mine;

  /// "10:42 AM" from the message's send time, if it has one.
  String? get _time {
    final raw =
        message['createdAt'] ??
        message['sentAt'] ??
        message['timestamp'] ??
        message['time'];
    if (raw == null) return null;
    final parsed = raw is num
        ? DateTime.fromMillisecondsSinceEpoch(raw.toInt())
        : DateTime.tryParse(raw.toString());
    if (parsed == null) return null;
    final local = parsed.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${local.hour < 12 ? 'AM' : 'PM'}';
  }

  @override
  Widget build(BuildContext context) {
    final text = (message['message'] ?? message['content'] ?? '').toString();
    final time = _time;
    final read = message['read'] == true;
    final metaColor = mine ? Colors.white70 : colorRegularSubText;
    const corner = Radius.circular(12);
    const tail = Radius.circular(4);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 7),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.75,
        ),
        decoration: BoxDecoration(
          color: mine ? colorsecondary : colorSurface,
          border: mine ? null : Border.all(color: themed(0xFFE6E7EB)),
          borderRadius: BorderRadius.only(
            topLeft: corner,
            topRight: corner,
            bottomLeft: mine ? corner : tail,
            bottomRight: mine ? tail : corner,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              child: AppLocalizedText(
                text,
                translate: false,
                style: TextStyle(
                  fontFamily: Fonts.satoshiMedium,
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w500,
                  height: 1.35,
                  color: mine ? Colors.white : colorregulartext,
                ),
              ),
            ),
            if (time != null || mine) ...[
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (time != null)
                    AppLocalizedText(
                      time,
                      translate: false,
                      style: TextStyle(
                        fontFamily: Fonts.satoshiRegular,
                        fontSize: Fonts.sizeRegular - 1,
                        color: metaColor,
                      ),
                    ),
                  if (mine) ...[
                    if (time != null) const SizedBox(width: 4),
                    Icon(
                      read ? Icons.done_all_rounded : Icons.done_rounded,
                      size: 14,
                      color: metaColor,
                      semanticLabel: read ? 'Read' : null,
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ChatNotice extends StatelessWidget {
  const _ChatNotice({
    required this.icon,
    required this.text,
    required this.color,
    required this.background,
    this.onRetry,
  });

  final IconData icon;
  final String text;
  final Color color;
  final Color background;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.fromLTRB(25, 8, 25, 0),
    padding: EdgeInsets.fromLTRB(12, onRetry == null ? 10 : 4, 4, 4),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: onRetry == null ? 6 : 0),
            child: AppLocalizedText(
              text,
              style: TextStyle(
                fontFamily: Fonts.satoshiMedium,
                fontSize: Fonts.sizeRegular,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ),
        if (onRetry != null)
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(
              foregroundColor: colorsecondary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
              ),
            ),
            child: const AppLocalizedText(
              'Retry',
              style: TextStyle(
                fontSize: Fonts.sizeRegular,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    ),
  );
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: themed(0xFFEFF1FD),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.chat_bubble_outline_rounded,
              color: colorsecondary,
              size: 26,
            ),
          ),
          const SizedBox(height: 12),
          AppLocalizedText(
            'No messages yet',
            style: TextStyle(
              fontFamily: Fonts.satoshiBold,
              fontSize: Fonts.sizeBold,
              fontWeight: FontWeight.w700,
              color: colorregulartext,
            ),
          ),
          const SizedBox(height: 4),
          AppLocalizedText(
            'chat_start_hint'.tr(),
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
  );
}
