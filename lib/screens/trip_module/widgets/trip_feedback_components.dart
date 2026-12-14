import 'dart:io';

import 'package:movezodriver/core/widgets/route_rail.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../models/trip_offer_data.dart';
import '../screens/trip_chat_screen.dart';
import 'customer_dialer.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';

// Shared by Rate Your Trip and Support / Dispute. Sizes follow the Figma
// frames (402pt wide); label parameters are translation keys.

class FeedbackSectionTitle extends StatelessWidget {
  const FeedbackSectionTitle(this.title, {super.key, this.required = false});
  final String title;
  final bool required;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(text: title.tr()),
          if (required)
            TextSpan(
              text: ' *',
              style: TextStyle(color: themed(0xFFE5252A)),
            ),
        ],
      ),
      style: TextStyle(
        fontSize: Fonts.sizeBold,
        fontWeight: FontWeight.w700,
        color: colorregulartext,
      ),
    ),
  );
}

class FeedbackCard extends StatelessWidget {
  const FeedbackCard({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(10),
    ),
    child: child,
  );
}

/// Customer, route, call/chat and total amount of the trip.
class TripFeedbackSummary extends StatelessWidget {
  const TripFeedbackSummary({
    super.key,
    required this.offer,
    required this.tripId,
  });
  final TripOfferData offer;
  final String tripId;

  Future<void> _call(BuildContext context) =>
      dialCustomer(context, tripId: tripId, offerData: offer.raw);

  @override
  Widget build(BuildContext context) {
    Widget stop(Color dot, String text, {bool last = false}) => RouteRailRow(
      color: dot,
      lineHeight: Fonts.sizeRegular * 1.3,
      first: !last,
      last: last,
      child: AppLocalizedText(
        text,
        translate: false,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: Fonts.sizeRegular,
          height: 1.3,
          fontWeight: FontWeight.w600,
          color: colorregulartext,
        ),
      ),
    );
    Widget action(IconData icon, Color color, VoidCallback onTap) => InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Icon(icon, color: Colors.white, size: 18),
      ),
    );
    return FeedbackCard(
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: themed(0xFFF0F3FF),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: AppIcon(
                  CommonImages.User,
                  color: colorsecondary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppLocalizedText(
                      'feedback_customer'.tr(),
                      style: TextStyle(
                        fontSize: Fonts.sizeCaption,
                        color: colorRegularSubText,
                      ),
                    ),
                    Row(
                      children: [
                        Flexible(
                          child: AppLocalizedText(
                            offer.customerName,
                            translate: false,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: Fonts.sizeBold,
                              fontWeight: FontWeight.w700,
                              color: colorregulartext,
                            ),
                          ),
                        ),
                        if (offer.customerRating != '—') ...[
                          const SizedBox(width: 4),
                          AppIcon(
                            CommonImages.Star,
                            size: 12,
                            color: themed(0xFFFFB800),
                          ),
                          AppLocalizedText(
                            ' ${offer.customerRating}',
                            translate: false,
                            style: TextStyle(
                              fontSize: Fonts.sizeCaption,
                              color: colorRegularSubText,
                            ),
                          ),
                        ],
                      ],
                    ),
                    AppLocalizedText(
                      offer.vehicleType,
                      translate: false,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: Fonts.sizeCaption,
                        color: colorRegularSubText,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AppLocalizedText(
                    offer.orderId,
                    translate: false,
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular,
                      fontWeight: FontWeight.w700,
                      color: colorregulartext,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: themed(0xFFE6ECFE),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: AppLocalizedText(
                      'Delivered',
                      style: TextStyle(
                        fontSize: Fonts.sizeCaption,
                        fontWeight: FontWeight.w600,
                        color: colorsecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Divider(height: 20, color: themed(0xFFEFEFEF)),
          Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    stop(RouteDot.pickup, offer.pickupAddress),
                    stop(RouteDot.drop, offer.dropAddress, last: true),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              action(Icons.phone_rounded, colorsecondary, () => _call(context)),
              const SizedBox(width: 6),
              action(
                Icons.chat_bubble_outline_rounded,
                themed(0xFF191919),
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        TripChatScreen(tripId: tripId, orderId: offer.orderId),
                  ),
                ),
              ),
            ],
          ),
          Divider(height: 20, color: themed(0xFFEFEFEF)),
          Row(
            children: [
              Expanded(
                child: AppLocalizedText(
                  'feedback_total_amount'.tr(),
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    fontWeight: FontWeight.w600,
                    color: colorregulartext,
                  ),
                ),
              ),
              AppLocalizedText(
                offer.fare == '—' ? '—' : '₹${offer.fare}',
                translate: false,
                style: TextStyle(
                  fontSize: Fonts.sizeHeading,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A grid of selectable chips (three per row); [selected] holds keys.
class FeedbackChoiceGrid extends StatelessWidget {
  const FeedbackChoiceGrid({
    super.key,
    required this.options,
    required this.selected,
    required this.onToggle,
  });

  /// (translation key, icon).
  final List<(String, IconData)> options;
  final Set<String> selected;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) => FeedbackCard(
    child: LayoutBuilder(
      builder: (context, constraints) {
        const gap = 7.0;
        final width = (constraints.maxWidth - gap * 2) / 3;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (key, icon) in options)
              SizedBox(
                width: width,
                child: _Choice(
                  label: key,
                  icon: icon,
                  selected: selected.contains(key),
                  onTap: () => onToggle(key),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? colorsecondary : colorregulartext;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        constraints: const BoxConstraints(minHeight: 32),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? themed(0xFFEFF3FF) : colorSurface,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: selected ? colorsecondary : themed(0xFFDADADA),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
            Flexible(
              child: AppLocalizedText(
                label.tr(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: Fonts.sizeCaption,
                  height: 1.15,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Multi-line text with a "0/500" counter.
class FeedbackTextBox extends StatelessWidget {
  const FeedbackTextBox({
    super.key,
    required this.controller,
    required this.hint,
    this.maxLength = 500,
    this.minLines = 4,
    this.errorText,
    this.onChanged,
  });
  final TextEditingController controller;

  /// Translation key.
  final String hint;
  final int maxLength;
  final int minLines;
  final String? errorText;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => FeedbackCard(
    child: TextField(
      controller: controller,
      onChanged: onChanged,
      minLines: minLines,
      maxLines: minLines + 2,
      maxLength: maxLength,
      style: TextStyle(fontSize: Fonts.sizeRegular, color: colorregulartext),
      decoration: InputDecoration(
        hintText: hint.tr(),
        hintStyle: TextStyle(
          fontSize: Fonts.sizeRegular,
          fontStyle: FontStyle.italic,
          color: colorRegularSubText,
        ),
        errorText: errorText,
        counterStyle: TextStyle(
          fontSize: Fonts.sizeCaption,
          color: colorRegularSubText,
        ),
        contentPadding: const EdgeInsets.all(10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: themed(0xFFDADADA)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: themed(0xFFDADADA)),
        ),
      ),
    ),
  );
}

/// Picked photos plus an "Upload Media" tile (up to [max]).
class FeedbackMediaPicker extends StatelessWidget {
  const FeedbackMediaPicker({
    super.key,
    required this.files,
    required this.onChanged,
    this.max = 4,
    this.picker,
  });
  final List<XFile> files;
  final ValueChanged<List<XFile>> onChanged;
  final int max;
  final ImagePicker? picker;

  Future<void> _add() async {
    final picked = await (picker ?? ImagePicker()).pickMultiImage(
      imageQuality: 70,
      maxWidth: 1600,
    );
    if (picked.isEmpty) return;
    onChanged([...files, ...picked].take(max).toList());
  }

  @override
  Widget build(BuildContext context) => FeedbackCard(
    child: LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final size = (constraints.maxWidth - gap * 3) / 4;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (i, file) in files.indexed)
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      File(file.path),
                      width: size,
                      height: size,
                      fit: BoxFit.cover,
                    ),
                  ),
                  Positioned(
                    top: 2,
                    right: 2,
                    child: InkWell(
                      onTap: () => onChanged([...files]..removeAt(i)),
                      child: const CircleAvatar(
                        radius: 9,
                        backgroundColor: Colors.black54,
                        child: Icon(Icons.close, size: 12, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            if (files.length < max)
              InkWell(
                onTap: _add,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    color: themed(0xFFF7F7F8),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: themed(0xFFE2E2E2)),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_rounded, color: colorregulartext),
                      AppLocalizedText(
                        'Upload Media',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: Fonts.sizeCaption,
                          color: colorRegularSubText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}
