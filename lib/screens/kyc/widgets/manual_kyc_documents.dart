import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/widgets/in_app_camera.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../profile/provider/profile_provider.dart';
import '../provider/kyc_provider.dart';
import 'kyc_form_components.dart';
import 'licence_class_picker.dart';
import '../../../core/constants/design_metrics.dart';

/// The Manual tab: one form with every pending document — the e-Aadhaar
/// PDF, the PAN number and photo, the licence number and photo — and one
/// Submit that sends each to its API (aadhaar/manual/verify, pan/verify,
/// driving-license/verify). Surepass checks each; when it can't, the
/// document goes to an admin and shows as Pending until approved.
/// Documents already verified (e.g. by DigiLocker) or with an admin are
/// left out, so only what is still missing is asked for.
class ManualKycDocuments extends StatefulWidget {
  const ManualKycDocuments({super.key, this.onChanged, this.load = false});

  /// After the documents were submitted (some may have failed).
  final VoidCallback? onChanged;

  /// Loads the saved KYC and document states on open (the KYC screen loads
  /// them itself).
  final bool load;

  @override
  State<ManualKycDocuments> createState() => _ManualKycDocumentsState();
}

/// What was picked for one document, and its errors. Number errors show
/// on their own field; [error] is only about the file (none picked, wrong
/// type, or the upload failed); [dobError] shows under the date of birth.
class _Pick {
  String? path;
  String? name;
  String? error;
  String? dobError;
}

class _ManualKycDocumentsState extends State<ManualKycDocuments> {
  final _picks = {for (final type in _types) type: _Pick()};
  bool _submitted = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _prefillAadhaar());
    if (!widget.load) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final kyc = context.read<KycProvider>();
      kyc.loadKyc();
      kyc.loadStoredDocuments();
      kyc.loadDocumentStatuses();
    });
  }

  static const _types = ['aadhaar', 'pan', 'drivingLicence'];

  /// The Aadhaar name and year of birth from the profile, when empty.
  void _prefillAadhaar() {
    if (!mounted) return;
    final kyc = context.read<KycProvider>();
    final profile = context.read<ProfileProvider?>();
    if (profile == null) return;
    if (kyc.aadhaarNameController.text.trim().isEmpty &&
        profile.fullName.isNotEmpty) {
      kyc.aadhaarNameController.text = profile.fullName;
    }
    final dob = profile.dateOfBirthForApi;
    if (kyc.aadhaarYobController.text.trim().isEmpty && dob.length >= 4) {
      kyc.aadhaarYobController.text = dob.substring(0, 4);
    }
    // The licence date of birth, DD/MM/YYYY.
    final date = DateTime.tryParse(dob);
    if (kyc.licenceDobController.text.trim().isEmpty && date != null) {
      kyc.licenceDobController.text = DateFormat('dd/MM/yyyy').format(date);
    }
  }

  static bool _verified(KycProvider kyc, String type) => switch (type) {
    'aadhaar' => kyc.isAadhaarDone,
    'pan' => kyc.isPanDone,
    _ => kyc.isLicenceDone,
  };

  /// Still to upload: not verified and not with an admin.
  static List<String> _pending(KycProvider kyc) => _types
      .where((type) => !_verified(kyc, type) && !kyc.isUnderReview(type))
      .toList();

  static String _title(String type) => switch (type) {
    'aadhaar' => 'kyc_aadhaar_card',
    'pan' => 'pan',
    _ => 'driving_licence',
  };

  Future<void> _pick(String type) async {
    final pick = _picks[type]!;
    setState(() => pick.error = null);
    final String? path;
    final String name;
    final int bytes;
    if (type == 'aadhaar') {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      if (file == null || file.path == null) return;
      path = file.path;
      name = file.name;
      // Nullable from file_picker 13 on (unknown size).
      final int? length = await file.length();
      bytes = length ?? 0;
    } else {
      final source = await _chooseSource();
      if (source == null) return;
      // Scaled down so a phone photo fits the 1 MB limit.
      if (!mounted) return;
      final photo = await pickPhoto(
        context,
        source,
        maxWidth: 1600,
        imageQuality: 75,
      );
      if (photo == null) return;
      path = photo.path;
      name = photo.name;
      bytes = await photo.length();
    }
    if (!mounted) return;
    final error = KycProvider.manualFileErrorFor(type, name, bytes);
    setState(() {
      pick.error = error;
      pick.path = error == null ? path : null;
      pick.name = error == null ? name : null;
    });
  }

  Future<ImageSource?> _chooseSource() => showModalBottomSheet<ImageSource>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: AppLocalizedText('camera'.tr()),
            onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: AppLocalizedText('gallery'.tr()),
            onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );

  /// The typed number's error (shown on the Aadhaar / PAN / licence field).
  static String? _numberError(KycProvider kyc, String type) => switch (type) {
    'aadhaar' =>
      KycProvider.aadhaarNameErrorFor(kyc.aadhaarNameController.text) ??
          KycProvider.yobErrorFor(kyc.aadhaarYobController.text),
    'pan' => kyc.panErrorKey,
    'drivingLicence' =>
      kyc.drivingLicenceErrorKey ?? kyc.drivingLicenceTypesErrorKey,
    _ => null,
  };

  /// No file picked yet (shown under the file button).
  String? _fileError(String type) => _picks[type]!.path != null
      ? null
      : type == 'aadhaar'
      ? 'kyc_select_pdf_first'
      : 'kyc_select_photo_first';

  /// The licence date of birth (DD/MM/YYYY), shown under it.
  static String? _dobError(KycProvider kyc, String type) =>
      type == 'drivingLicence'
      ? KycProvider.licenceDobErrorFor(kyc.licenceDobController.text)
      : null;

  /// Checks every pending document, then sends each to its API in turn.
  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final kyc = context.read<KycProvider>();
    final profile = context.read<ProfileProvider?>();
    final pending = _pending(kyc);
    setState(() {
      _submitted = true;
      for (final type in pending) {
        _picks[type]!
          ..error = _fileError(type)
          ..dobError = _dobError(kyc, type);
      }
    });
    if (pending.any(
      (type) =>
          _numberError(kyc, type) != null ||
          _picks[type]!.error != null ||
          _picks[type]!.dobError != null,
    )) {
      return;
    }

    setState(() => _sending = true);
    // A profile without a date of birth gets the licence one.
    if (pending.contains('drivingLicence') &&
        profile != null &&
        !profile.hasDateOfBirth &&
        !await (profile
              ..dateOfBirthController.text = kyc.licenceDobController.text)
            .saveDateOfBirth()) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _picks['drivingLicence']!.dobError =
            profile.errorMessage ?? 'network_error';
      });
      return;
    }

    final verified = <String>[];
    final review = <String>[];
    for (final type in pending) {
      final pick = _picks[type]!;
      final result = await kyc.uploadManualDocument(
        type,
        pick.path!,
        // The licence check matches the date of birth (YYYY-MM-DD).
        dob: type == 'drivingLicence'
            ? KycProvider.apiDate(kyc.licenceDobController.text)
            : null,
      );
      if (!mounted) return;
      setState(() {
        if (result.error != null) {
          pick.error = result.error;
          return;
        }
        if (result.state == null) return;
        pick
          ..path = null
          ..name = null
          ..error = null;
        (result.state == KycDocumentState.verified ? verified : review).add(
          type,
        );
      });
    }
    if (!mounted) return;
    setState(() => _sending = false);
    if (verified.isEmpty && review.isEmpty) return;

    String names(List<String> types) =>
        types.map((type) => _title(type).tr()).join(' & ');
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: AppLocalizedText(
            [
              if (verified.isNotEmpty)
                'kyc_manual_doc_verified'.tr(args: [names(verified)]),
              if (review.isNotEmpty)
                'kyc_manual_doc_review'.tr(args: [names(review)]),
            ].join(' '),
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: review.isEmpty ? Colors.green.shade700 : null,
        ),
      );
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final kyc = context.watch<KycProvider>();
    final pending = _pending(kyc);
    if (pending.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('manual-kyc-documents'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final type in pending) ...[
          _ManualDocumentSection(
            type: type,
            title: _title(type),
            pick: _picks[type]!,
            state: kyc.documentState(type),
            rejectionReason: kyc.rejectionReason(type),
            showFieldErrors: _submitted,
            disabled: _sending,
            // Always asked: the licence check needs it.
            askDateOfBirth: true,
            dateOfBirthController: kyc.licenceDobController,
            onPick: () => _pick(type),
            // Typing fixes the number (its error is live); the file error
            // stays until a file is picked.
            onEdited: () => setState(() {}),
            onDateOfBirthEdited: () =>
                setState(() => _picks[type]!.dobError = null),
          ),
          const SizedBox(height: 14),
        ],
        MovezoPrimaryButton(
          key: const ValueKey('manual-kyc-submit'),
          label: 'submit'.tr(),
          loading: _sending,
          onPressed: _sending ? null : _submit,
        ),
      ],
    );
  }
}

/// One pending document's fields: its number (PAN, licence), the date of
/// birth when the licence needs it, and the file to upload.
class _ManualDocumentSection extends StatelessWidget {
  const _ManualDocumentSection({
    required this.type,
    required this.title,
    required this.pick,
    required this.state,
    required this.rejectionReason,
    required this.showFieldErrors,
    required this.disabled,
    required this.askDateOfBirth,
    required this.dateOfBirthController,
    required this.onPick,
    required this.onEdited,
    required this.onDateOfBirthEdited,
  });

  final String type;
  final String title;
  final _Pick pick;
  final KycDocumentState state;
  final String? rejectionReason;
  final bool showFieldErrors;
  final bool disabled;
  final bool askDateOfBirth;
  final TextEditingController? dateOfBirthController;
  final VoidCallback onPick;
  final VoidCallback onEdited;
  final VoidCallback onDateOfBirthEdited;

  bool get _aadhaar => type == 'aadhaar';

  @override
  Widget build(BuildContext context) {
    final kyc = context.read<KycProvider>();
    return Container(
      key: ValueKey('manual-kyc-$type'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: themed(0xFFE7E7E7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                switch (type) {
                  'aadhaar' => Icons.fingerprint_rounded,
                  'pan' => Icons.credit_card_rounded,
                  _ => Icons.badge_outlined,
                },
                size: 20,
                color: colorsecondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppLocalizedText(
                  title.tr(),
                  style: TextStyle(
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
              ),
              _StateChip(state: state),
            ],
          ),
          const SizedBox(height: 8),
          if (state == KycDocumentState.rejected) ...[
            AppLocalizedText(
              rejectionReason == null
                  ? 'kyc_admin_rejected'.tr()
                  : 'kyc_admin_rejected_reason'.tr(args: [rejectionReason!]),
              style: TextStyle(
                fontSize: Fonts.sizeRegular + 0.5,
                fontWeight: FontWeight.w600,
                color: Colors.red.shade700,
              ),
            ),
            const SizedBox(height: 6),
          ],
          AppLocalizedText(
            switch (type) {
              'aadhaar' => 'kyc_manual_aadhaar_desc',
              'pan' => 'kyc_manual_pan_desc',
              _ => 'kyc_manual_dl_desc',
            }.tr(),
            style: TextStyle(
              fontSize: Fonts.sizeRegular + 0.5,
              height: 1.4,
              color: colorRegularSubText,
            ),
          ),
          const SizedBox(height: 12),
          // Name and year of birth as on the Aadhaar (sent as fullName and
          // yob with the PDF).
          if (_aadhaar) ...[
            KycTextField(
              label: 'kyc_aadhaar_full_name',
              controller: kyc.aadhaarNameController,
              textCapitalization: TextCapitalization.words,
              errorText: showFieldErrors
                  ? KycProvider.aadhaarNameErrorFor(
                      kyc.aadhaarNameController.text,
                    )?.tr()
                  : null,
              onChanged: (_) => onEdited(),
              inputFormatters: [LengthLimitingTextInputFormatter(80)],
            ),
            const SizedBox(height: 12),
            KycTextField(
              label: 'kyc_aadhaar_yob',
              controller: kyc.aadhaarYobController,
              // Four digits, e.g. 1990.
              hintText: 'YYYY',
              keyboardType: TextInputType.number,
              errorText: showFieldErrors
                  ? KycProvider.yobErrorFor(kyc.aadhaarYobController.text)?.tr()
                  : null,
              onChanged: (_) => onEdited(),
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(4),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (type == 'pan') ...[
            KycTextField(
              label: 'pan_number',
              controller: kyc.panNumberController,
              errorText: showFieldErrors ? kyc.panErrorKey?.tr() : null,
              onChanged: (_) => onEdited(),
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
                LengthLimitingTextInputFormatter(10),
                UpperCaseTextFormatter(),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (type == 'drivingLicence') ...[
            KycTextField(
              label: 'driving_licence_no',
              controller: kyc.drivingLicenceNumberController,
              errorText: showFieldErrors
                  ? kyc.drivingLicenceErrorKey?.tr()
                  : null,
              onChanged: (_) => onEdited(),
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [
                // Allows the card's printed spacing, e.g. "MH14 20110062821".
                FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 \-]')),
                LengthLimitingTextInputFormatter(20),
                UpperCaseTextFormatter(),
              ],
            ),
            // The classes on the licence (drivingLicenceTypes), saved
            // before the licence is verified.
            const SizedBox(height: 12),
            LicenceClassPicker(
              errorText: showFieldErrors
                  ? kyc.drivingLicenceTypesErrorKey?.tr()
                  : null,
              onChanged: onEdited,
            ),
            // The licence check matches the profile date of birth.
            if (askDateOfBirth && dateOfBirthController != null) ...[
              const SizedBox(height: 12),
              KycTextField(
                label: 'dob',
                controller: dateOfBirthController!,
                icon: Icons.calendar_today_outlined,
                birthDate: true,
                errorText: pick.dobError?.tr(),
                onChanged: (_) => onDateOfBirthEdited(),
              ),
              const SizedBox(height: 5),
              AppLocalizedText(
                'kyc_dob_for_licence'.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  color: colorRegularSubText,
                ),
              ),
            ],
            const SizedBox(height: 12),
          ],
          // A picked photo shows as a thumbnail, not as its file name.
          if (!_aadhaar && pick.path != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: Image.file(
                File(pick.path!),
                key: ValueKey('manual-kyc-thumbnail-$type'),
                height: 130,
                width: double.infinity,
                fit: BoxFit.cover,
                cacheHeight: 390,
                errorBuilder: (_, _, _) => const SizedBox(
                  height: 60,
                  child: Icon(Icons.image_outlined),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          OutlinedButton.icon(
            key: ValueKey('manual-kyc-pick-$type'),
            onPressed: disabled ? null : onPick,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(44),
              alignment: Alignment.centerLeft,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
              ),
            ),
            icon: Icon(
              pick.name == null
                  ? (_aadhaar
                        ? Icons.upload_file_rounded
                        : Icons.add_a_photo_outlined)
                  : Icons.check_circle_rounded,
              color: pick.name == null ? colorsecondary : colorGreen,
            ),
            label: AppLocalizedText(
              _aadhaar
                  ? pick.name ?? 'kyc_select_pdf'.tr()
                  : (pick.name == null
                            ? 'kyc_select_photo'
                            : 'kyc_change_photo')
                        .tr(),
              translate: false,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (kyc.isUploading(type)) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(color: colorsecondary),
          ],
          if (pick.error != null) ...[
            const SizedBox(height: 8),
            AppLocalizedText(
              // Generic messages name this section's document.
              switch (pick.error!) {
                'kyc_upload_failed' => switch (type) {
                  'aadhaar' => 'kyc_aadhaar_upload_failed',
                  'pan' => 'kyc_pan_upload_failed',
                  _ => 'kyc_licence_upload_failed',
                },
                'kyc_select_photo_first' =>
                  type == 'pan'
                      ? 'kyc_select_pan_photo_first'
                      : 'kyc_select_licence_photo_first',
                final other => other,
              }.tr(),
              style: TextStyle(fontSize: Fonts.sizeRegular, color: error),
            ),
          ],
        ],
      ),
    );
  }
}

class _StateChip extends StatelessWidget {
  const _StateChip({required this.state});
  final KycDocumentState state;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (state) {
      KycDocumentState.verified => ('kyc_verified_tag', colorGreen),
      KycDocumentState.reviewPending => (
        'kyc_under_review',
        Colors.orange.shade700,
      ),
      KycDocumentState.rejected => ('kyc_rejected', Colors.red.shade700),
      KycDocumentState.notStarted => ('kyc_not_uploaded', colorDarkGrey),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: AppLocalizedText(
        label.tr(),
        style: TextStyle(
          fontSize: Fonts.sizeRegular - 0.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
