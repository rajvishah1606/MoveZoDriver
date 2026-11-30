import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../data/trip_feedback_repository.dart';
import '../models/trip_offer_data.dart';
import '../widgets/trip_feedback_components.dart';

/// Raise a dispute on a trip: reasons, a description and photos.
class SupportDisputeScreen extends StatefulWidget {
  const SupportDisputeScreen({
    super.key,
    required this.tripId,
    required this.offerData,
    this.repository = const PendingTripFeedbackRepository(),
    this.imagePicker,
  });
  final String tripId;
  final Map<String, dynamic> offerData;
  final TripFeedbackRepository repository;
  final ImagePicker? imagePicker;

  static const reasons = <(String, IconData)>[
    ('dispute_delayed', Icons.schedule_rounded),
    ('dispute_damage', Icons.inventory_2_outlined),
    ('dispute_charges', Icons.calculate_outlined),
    ('dispute_short', Icons.swap_vert_rounded),
    ('dispute_communication', Icons.chat_bubble_outline_rounded),
    ('dispute_other', Icons.more_horiz_rounded),
  ];

  /// Shortest description accepted.
  static const minDescription = 10;

  @override
  State<SupportDisputeScreen> createState() => _SupportDisputeScreenState();
}

class _SupportDisputeScreenState extends State<SupportDisputeScreen> {
  late final _offer = TripOfferData(widget.offerData);
  final _description = TextEditingController();
  final _reasons = <String>{};
  List<XFile> _media = const [];
  bool _showErrors = false;
  bool _sending = false;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  String? get _reasonError =>
      _reasons.isEmpty ? 'dispute_reason_required' : null;

  String? get _descriptionError =>
      _description.text.trim().length < SupportDisputeScreen.minDescription
      ? 'dispute_description_required'
      : null;

  Future<void> _submit() async {
    setState(() => _showErrors = true);
    final error = _reasonError ?? _descriptionError;
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade700,
          content: AppLocalizedText(
            error.tr(args: ['${SupportDisputeScreen.minDescription}']),
          ),
        ),
      );
      return;
    }
    setState(() => _sending = true);
    final sent = await widget.repository.raiseDispute(
      TripDispute(
        tripId: widget.tripId,
        reasons: _reasons.toList(),
        description: _description.text.trim(),
        mediaPaths: [for (final file in _media) file.path],
      ),
    );
    if (!mounted) return;
    setState(() => _sending = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: AppLocalizedText(
          (sent ? 'dispute_submitted' : 'feedback_send_failed').tr(),
        ),
      ),
    );
    if (sent) Navigator.maybePop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: colorbackground,
    appBar: const CommonAppBar(
      title: 'dispute_title',
      subtitle: 'dispute_subtitle',
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(25, 16, 25, 24),
      children: [
        TripFeedbackSummary(offer: _offer, tripId: widget.tripId),
        const FeedbackSectionTitle('dispute_reason', required: true),
        FeedbackChoiceGrid(
          options: SupportDisputeScreen.reasons,
          selected: _reasons,
          onToggle: (key) => setState(
            () => _reasons.contains(key)
                ? _reasons.remove(key)
                : _reasons.add(key),
          ),
        ),
        if (_showErrors && _reasonError != null)
          Padding(
            padding: const EdgeInsets.only(top: 5, left: 4),
            child: AppLocalizedText(
              _reasonError!.tr(),
              style: TextStyle(fontSize: 11, color: error),
            ),
          ),
        const FeedbackSectionTitle('dispute_description', required: true),
        FeedbackTextBox(
          controller: _description,
          hint: 'dispute_description_hint',
          minLines: 3,
          maxLength: 300,
          onChanged: (_) {
            if (_showErrors) setState(() {});
          },
          errorText: _showErrors && _descriptionError != null
              ? _descriptionError!.tr(
                  args: ['${SupportDisputeScreen.minDescription}'],
                )
              : null,
        ),
        const FeedbackSectionTitle('dispute_media'),
        FeedbackMediaPicker(
          files: _media,
          picker: widget.imagePicker,
          onChanged: (files) => setState(() => _media = files),
        ),
        const SizedBox(height: 18),
        MovezoPrimaryButton(
          label: 'dispute_submit'.tr(),
          loading: _sending,
          onPressed: _sending ? null : _submit,
        ),
      ],
    ),
  );
}
