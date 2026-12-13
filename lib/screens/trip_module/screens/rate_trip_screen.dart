import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../data/trip_feedback_repository.dart';
import '../models/trip_offer_data.dart';
import '../widgets/trip_feedback_components.dart';
import '../../../core/constants/design_metrics.dart';

/// Driver's rating of a finished trip, with optional comment and tip.
class RateTripScreen extends StatefulWidget {
  const RateTripScreen({
    super.key,
    required this.tripId,
    required this.offerData,
    this.repository = const PendingTripFeedbackRepository(),
  });
  final String tripId;
  final Map<String, dynamic> offerData;
  final TripFeedbackRepository repository;

  static const highlights = <(String, IconData)>[
    ('rate_on_time', Icons.schedule_rounded),
    ('rate_careful_handling', Icons.inventory_2_outlined),
    ('rate_polite', Icons.person_outline_rounded),
    ('rate_clean_vehicle', Icons.auto_awesome_outlined),
    ('rate_communication', Icons.chat_bubble_outline_rounded),
    ('rate_reasonable_price', Icons.calculate_outlined),
  ];

  static const quickTips = [20, 30, 40];

  @override
  State<RateTripScreen> createState() => _RateTripScreenState();
}

class _RateTripScreenState extends State<RateTripScreen> {
  late final _offer = TripOfferData(widget.offerData);
  final _comment = TextEditingController();
  final _tip = TextEditingController();
  final _liked = <String>{};
  int _stars = 0;
  bool _sending = false;

  static const _starLabels = [
    'rate_poor',
    'rate_fair',
    'rate_good',
    'rate_very_good',
    'rate_excellent',
  ];

  @override
  void dispose() {
    _comment.dispose();
    _tip.dispose();
    super.dispose();
  }

  void _leave() => Navigator.popUntil(context, (route) => route.isFirst);

  Future<void> _submit() async {
    if (_stars == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade700,
          content: AppLocalizedText('rate_choose_stars'.tr()),
        ),
      );
      return;
    }
    setState(() => _sending = true);
    final sent = await widget.repository.rate(
      TripRating(
        tripId: widget.tripId,
        stars: _stars,
        highlights: _liked.toList(),
        comment: _comment.text.trim(),
        tip: num.tryParse(_tip.text.trim()),
      ),
    );
    if (!mounted) return;
    setState(() => _sending = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: AppLocalizedText(
          (sent ? 'rate_thanks' : 'feedback_send_failed').tr(),
        ),
      ),
    );
    if (sent) _leave();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: colorbackground,
    appBar: const CommonAppBar(
      title: 'rate_trip_title',
      subtitle: 'rate_trip_subtitle',
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(25, 16, 25, 24),
      children: [
        TripFeedbackSummary(offer: _offer, tripId: widget.tripId),
        const FeedbackSectionTitle('rate_best_match'),
        FeedbackCard(
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 1; i <= 5; i++)
                    IconButton(
                      onPressed: () => setState(() => _stars = i),
                      icon: Icon(
                        i <= _stars
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        size: 32,
                        color: i <= _stars
                            ? colorsecondary
                            : themed(0xFF9A9A9A),
                      ),
                    ),
                ],
              ),
              AppLocalizedText(
                _stars == 0
                    ? 'rate_tap_stars'.tr()
                    : _starLabels[_stars - 1].tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeRegular + 1,
                  fontWeight: FontWeight.w600,
                  color: _stars == 0 ? colorRegularSubText : colorsecondary,
                ),
              ),
            ],
          ),
        ),
        const FeedbackSectionTitle('rate_what_liked'),
        FeedbackChoiceGrid(
          options: RateTripScreen.highlights,
          selected: _liked,
          onToggle: (key) => setState(
            () => _liked.contains(key) ? _liked.remove(key) : _liked.add(key),
          ),
        ),
        const FeedbackSectionTitle('rate_comment'),
        FeedbackTextBox(controller: _comment, hint: 'rate_comment_hint'),
        const FeedbackSectionTitle('rate_tip'),
        FeedbackCard(
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: themed(0xFFDADADA)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _tip,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(5),
                    ],
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular,
                      color: colorregulartext,
                    ),
                    decoration: InputDecoration(
                      hintText: 'rate_tip_hint'.tr(),
                      hintStyle: TextStyle(
                        fontSize: Fonts.sizeRegular,
                        fontStyle: FontStyle.italic,
                        color: colorRegularSubText,
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
                for (final amount in RateTripScreen.quickTips)
                  InkWell(
                    onTap: () => setState(() => _tip.text = '$amount'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: AppLocalizedText(
                        '₹$amount',
                        translate: false,
                        style: TextStyle(
                          fontSize: Fonts.sizeRegular,
                          fontWeight: FontWeight.w700,
                          color: colorsecondary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        MovezoPrimaryButton(
          label: 'rate_now'.tr(),
          loading: _sending,
          onPressed: _sending ? null : _submit,
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 46,
          child: OutlinedButton(
            onPressed: _sending ? null : _leave,
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: themed(0xFFDADADA)),
              foregroundColor: colorregulartext,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
              ),
            ),
            child: AppLocalizedText(
              'rate_skip'.tr(),
              style: const TextStyle(
                fontSize: Fonts.sizeBold,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
