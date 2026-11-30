import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/widgets/in_app_camera.dart';

import '../../../core/constants/app_text_styles.dart';
import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/design_metrics.dart';
import '../../../core/utils/image_url_utils.dart';
import '../../../core/widgets/movezo_auth_header.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../../../core/widgets/movezo_surface_card.dart';
import '../../../core/widgets/movezo_field_decoration.dart';
import '../../vehicle/widgets/vehicle_option_sheet.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';
import '../../../core/services/face_check.dart';

const int _maximumImageBytes = 500 * 1024;

Future<bool> _validateImageSize(BuildContext context, XFile image) async {
  final extension = image.path.split('.').last.toLowerCase();
  if (!{'jpg', 'jpeg', 'png'}.contains(extension)) {
    if (!context.mounted) return false;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: AppLocalizedText('unsupported_image_type'.tr()),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red.shade700,
        ),
      );
    return false;
  }
  final size = await image.length();
  if (size <= _maximumImageBytes) return true;
  if (!context.mounted) return false;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: AppLocalizedText('image_size_limit'.tr()),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.red.shade700,
      ),
    );
  return false;
}

class KycFormPage extends StatelessWidget {
  const KycFormPage({
    super.key,
    required this.title,
    required this.children,
    required this.onNext,
    this.onSkip,
    this.onBack,
    this.isLoading = false,
    this.buttonLabel = 'next',
    this.subtitle = 'signup_subtitle',
    this.showLogo = true,
    this.errorText,
    this.aboveCard,
    this.showButton = true,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;
  final VoidCallback onNext;
  final VoidCallback? onSkip;
  final VoidCallback? onBack;
  final bool isLoading;
  final String buttonLabel;
  final bool showLogo;
  final String? errorText;

  /// Content shown between the title and the form card (stored KYC documents).
  final Widget? aboveCard;

  /// False when the page's own content finishes the step (e.g. DigiLocker).
  final bool showButton;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) onBack?.call();
      },
      child: Scaffold(
        backgroundColor: colorbackground,
        body: SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(25, showLogo ? 0 : 25, 25, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  children: [
                    if (showLogo)
                      MovezoAuthHeader(
                        title: title.tr(),
                        subtitle: subtitle.tr(),
                      )
                    else
                      _KycCompactHeader(title: title, subtitle: subtitle),
                    if (onSkip != null)
                      Positioned(
                        top: 0,
                        right: 0,
                        child: TextButton(
                          onPressed: onSkip,
                          child: AppLocalizedText(
                            'skip'.tr(),
                            // Readable tap target at the top of the page.
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 15),
                if (aboveCard != null) ...[
                  aboveCard!,
                  const SizedBox(height: 15),
                ],

                // Nothing to show (e.g. a read-only page of cards above):
                // no empty card.
                if (children.isNotEmpty || errorText != null || showButton)
                  MovezoSurfaceCard(
                    padding: const EdgeInsets.all(13),
                    child: Column(
                      children: [
                        ...children,
                        if (errorText != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: error.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: AppLocalizedText(
                              errorText!,
                              style: TextStyle(
                                color: error,
                                fontFamily: Fonts.satoshiRegular,
                                fontSize: Fonts.sizeRegular,
                                height: 1.3,
                              ),
                            ),
                          ),
                        ],
                        if (showButton) ...[
                          const SizedBox(height: 15),
                          MovezoPrimaryButton(
                            label: (isLoading ? 'please_wait' : buttonLabel)
                                .tr(),
                            onPressed: isLoading ? null : onNext,
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _KycCompactHeader extends StatelessWidget {
  const _KycCompactHeader({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 58,
    child: Stack(
      alignment: Alignment.center,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: IconButton(
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.chevron_left_rounded),
            constraints: const BoxConstraints.tightFor(width: 36, height: 36),
            padding: EdgeInsets.zero,
            style: IconButton.styleFrom(
              backgroundColor: colorSurface,
              side: BorderSide(color: colorAppBarButtonBorder),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(5),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 44),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppLocalizedText(
                title.tr(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bold,
              ),
              const SizedBox(height: 2),
              AppLocalizedText(
                subtitle.tr(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.regular,
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class KycTextField extends StatefulWidget {
  const KycTextField({
    super.key,
    required this.label,
    this.controller,
    this.icon,
    this.keyboardType,
    this.maxLines = 1,
    this.onChanged,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.futureDateOnly = false,
    this.birthDate = false,
    this.verified = false,
    this.errorText,
    this.fromDigilocker = false,
    this.lockedNote,
    this.hintText,
    this.blockPaste = false,
  });
  final String label;

  /// Must be typed: no paste (e.g. re-entering the account number).
  final bool blockPaste;
  final TextEditingController? controller;

  /// Shown while the field is empty, e.g. "YYYY".
  final String? hintText;
  final IconData? icon;
  final TextInputType? keyboardType;
  final int maxLines;
  final ValueChanged<String>? onChanged;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final String? errorText;

  /// For expiry dates: the picker only allows dates after today.
  final bool futureDateOnly;

  /// For date of birth: the picker allows 1954 up to 20 years before today.
  final bool birthDate;

  /// A green verified mark in the field; unlike [lockedNote] it stays
  /// editable (editing usually clears the verification).
  final bool verified;

  /// Value fetched from DigiLocker: read-only, with a note below.
  final bool fromDigilocker;

  /// Translation key of the source of a fetched value (e.g. "From RC"). Like
  /// [fromDigilocker], it makes the field read-only with this note below.
  final String? lockedNote;

  @override
  State<KycTextField> createState() => _KycTextFieldState();
}

class _KycTextFieldState extends State<KycTextField> {
  late TextEditingController _controller;
  late bool _ownsController;

  String? get _lockedNote =>
      widget.lockedNote ??
      (widget.fromDigilocker ? 'kyc_fetched_from_digilocker' : null);
  bool get _locked => _lockedNote != null;

  bool get _isDateField => widget.icon == Icons.calendar_today_outlined;
  bool get _canPickDate => _isDateField && !_locked;

  /// Date of birth is typed as DD/MM/YYYY (slashes added while typing);
  /// the calendar icon still opens the picker.
  bool get _typedDate => _isDateField && widget.birthDate && !_locked;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? TextEditingController();
  }

  /// Flutter reuses this state when another field takes this position (e.g.
  /// switching Bank to UPI), so follow the new controller; otherwise typing
  /// would go into the previous field's controller.
  @override
  void didUpdateWidget(KycTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller == oldWidget.controller) return;
    if (_ownsController) _controller.dispose();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? TextEditingController();
  }

  @override
  void dispose() {
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final DateTime firstDate;
    final DateTime lastDate;
    if (widget.birthDate) {
      firstDate = DateTime(1954);
      // Clamp the day so 29 Feb doesn't roll over into March.
      final adultYear = today.year - 20;
      final lastDay = DateUtils.getDaysInMonth(adultYear, today.month);
      lastDate = DateTime(
        adultYear,
        today.month,
        today.day > lastDay ? lastDay : today.day,
      );
    } else {
      firstDate = widget.futureDateOnly
          ? today.add(const Duration(days: 1))
          : DateTime(now.year - 20);
      lastDate = DateTime(now.year + 30);
    }
    DateTime initialDate = widget.birthDate
        ? lastDate
        : widget.futureDateOnly
        ? firstDate
        : now;
    try {
      final current = DateFormat('dd/MM/yyyy').parseStrict(_controller.text);
      if (!current.isBefore(firstDate) && !current.isAfter(lastDate)) {
        initialDate = current;
      }
    } catch (_) {}
    if (!mounted) return;
    final theme = Theme.of(context);
    final selected = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      initialDatePickerMode: widget.birthDate
          ? DatePickerMode.year
          : DatePickerMode.day,
      helpText: widget.label.tr(),
      builder: (context, child) => Theme(
        data: theme.copyWith(
          colorScheme: theme.colorScheme.copyWith(
            primary: colorPrimary,
            onPrimary: colorWhite,
          ),
          // The app's 10pt body text is too small for the picker's
          // year and day grids, so give it readable sizes and colours.
          datePickerTheme: DatePickerThemeData(
            backgroundColor: colorSurface,
            headerForegroundColor: colorregulartext,
            headerHelpStyle: const TextStyle(fontSize: 14),
            headerHeadlineStyle: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
            ),
            weekdayStyle: TextStyle(fontSize: 13, color: colorRegularSubText),
            dayStyle: const TextStyle(fontSize: 14),
            yearStyle: const TextStyle(fontSize: 16),
            dayForegroundColor: _pickerForeground(),
            yearForegroundColor: _pickerForeground(),
          ),
          textTheme: theme.textTheme.copyWith(
            titleSmall: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: colorregulartext,
            ),
            labelLarge: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        child: child!,
      ),
    );
    if (selected == null || !mounted) return;
    final value = DateFormat('dd/MM/yyyy').format(selected);
    _controller.text = value;
    widget.onChanged?.call(value);
    setState(() {});
  }

  static WidgetStateProperty<Color> _pickerForeground() =>
      WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return colorWhite;
        if (states.contains(WidgetState.disabled)) {
          return colorregulartext.withValues(alpha: 0.38);
        }
        return colorregulartext;
      });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          height: widget.maxLines == 1
              ? DesignMetrics.fieldHeight
              : 28.0 + (20.0 * widget.maxLines),
          decoration: BoxDecoration(
            color: colorSurface,
            borderRadius: BorderRadius.circular(DesignMetrics.fieldRadius),
            border: Border.all(
              color: widget.errorText == null ? colorAppBarButtonBorder : error,
            ),
          ),
          child: TextFormField(
            controller: _controller,
            enableInteractiveSelection: !widget.blockPaste,
            keyboardType: _typedDate
                ? TextInputType.number
                : widget.keyboardType,
            maxLines: widget.maxLines,
            textCapitalization: widget.textCapitalization,
            inputFormatters: _typedDate
                ? [DateInputFormatter()]
                : widget.inputFormatters,
            readOnly: (_isDateField && !_typedDate) || _locked,
            showCursor: (!_isDateField || _typedDate) && !_locked,
            textAlignVertical: widget.maxLines == 1
                ? TextAlignVertical.center
                : TextAlignVertical.top,
            onTap: _canPickDate && !_typedDate ? _selectDate : null,
            onChanged: widget.onChanged,
            style: TextStyle(
              color: colorregulartext,
              fontFamily: Fonts.satoshiRegular,
              fontSize: Fonts.sizeRegular,
              fontWeight: FontWeight.w400,
            ),
            decoration: MovezoFieldDecoration.build(
              label: widget.label.tr(),
              suffixIcon: _locked || widget.verified
                  ? Icon(Icons.verified_rounded, size: 18, color: colorGreen)
                  : widget.icon == null
                  ? null
                  : IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      onPressed: _canPickDate ? _selectDate : null,
                      icon: Icon(widget.icon, size: 18, color: colorDarkGrey),
                    ),
            ).copyWith(hintText: _typedDate ? 'DD/MM/YYYY' : widget.hintText),
          ),
        ),
        if (_lockedNote case final note?) ...[
          const SizedBox(height: 5),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: AppLocalizedText(
              note.tr(),
              style: TextStyle(
                color: colorGreen,
                fontFamily: Fonts.satoshiRegular,
                fontSize: Fonts.sizeRegular,
                height: 1.2,
              ),
            ),
          ),
        ],
        if (widget.errorText != null) ...[
          const SizedBox(height: 5),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: AppLocalizedText(
              widget.errorText!,
              style: TextStyle(
                color: error,
                fontFamily: Fonts.satoshiRegular,
                fontSize: Fonts.sizeRegular,
                height: 1.2,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Formats typed digits as DD/MM/YYYY, adding each "/" as soon as the day
/// or month is complete. Deleting doesn't re-add a slash.
class DateInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 8) digits = digits.substring(0, 8);
    final adding = newValue.text.length > oldValue.text.length;
    final text = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i == 2 || i == 4) text.write('/');
      text.write(digits[i]);
    }
    if (adding && (digits.length == 2 || digits.length == 4)) text.write('/');
    final formatted = text.toString();
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(
    text: newValue.text.toUpperCase(),
    selection: newValue.selection,
    composing: TextRange.empty,
  );
}

class KycDropdownField extends StatelessWidget {
  const KycDropdownField({
    super.key,
    required this.label,
    required this.controller,
    required this.items,
    this.itemLabel,
    this.onChanged,
    this.errorText,
    this.isLoading = false,
    this.lockedNote,
    this.showRawValues = false,
  });

  final String label;
  final TextEditingController controller;
  final List<String> items;

  /// Show items exactly as they are (codes like "LMV-TR"), not made
  /// readable.
  final bool showRawValues;

  /// Text shown for an item when it differs from the saved value (e.g. a
  /// vehicle type's name for its code).
  final String Function(String value)? itemLabel;
  final ValueChanged<String>? onChanged;
  final String? errorText;
  final bool isLoading;

  /// Translation key of the source of a fetched value (e.g. "From RC"):
  /// the selection is locked, with this note below.
  final String? lockedNote;

  /// [itemLabel]'s text when it has one for [value]; otherwise the value
  /// made readable, e.g. "goods_carrier" -> "Goods Carrier".
  String _displayValue(String value) {
    if (showRawValues) return value;
    final label = itemLabel?.call(value);
    return label == null || label == value ? _titleCase(value) : label;
  }

  static String _titleCase(String value) => value
      .split(RegExp(r'[_\s-]+'))
      .where((part) => part.isNotEmpty)
      .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
      .join(' ');

  /// Opens the options in a bottom sheet; the picked one is saved to
  /// [controller].
  Future<void> _pick(
    BuildContext context,
    List<String> values,
    String selected,
  ) async {
    final value = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: colorSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: VehicleOptionSheet(
          label: label,
          values: values,
          selected: selected,
          displayValue: _displayValue,
        ),
      ),
    );
    if (value == null || value == selected) return;
    controller.text = value;
    onChanged?.call(value);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    // Shows a value picked here or set from outside (e.g. RC autofill).
    valueListenable: controller,
    builder: (context, _, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final values = <String>{
      ...items.map((item) => item.trim()).where((item) => item.isNotEmpty),
      if (controller.text.trim().isNotEmpty) controller.text.trim(),
    }.toList();
    final selected = controller.text.trim();
    final canPick = !isLoading && lockedNote == null && values.isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Material(
          color: colorSurface,
          borderRadius: BorderRadius.circular(DesignMetrics.fieldRadius),
          child: InkWell(
            key: ValueKey('kyc-dropdown-$label'),
            borderRadius: BorderRadius.circular(DesignMetrics.fieldRadius),
            onTap: canPick ? () => _pick(context, values, selected) : null,
            child: Container(
              width: double.infinity,
              height: DesignMetrics.fieldHeight,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(DesignMetrics.fieldRadius),
                border: Border.all(
                  color: errorText == null ? colorAppBarButtonBorder : error,
                ),
              ),
              child: InputDecorator(
                isEmpty: selected.isEmpty,
                decoration: MovezoFieldDecoration.build(
                  label: label.tr(),
                  suffixIcon: isLoading
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(strokeWidth: 1.8),
                          ),
                        )
                      : lockedNote != null
                      ? Icon(
                          Icons.verified_rounded,
                          size: 18,
                          color: colorGreen,
                        )
                      : Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: colorDarkGrey,
                        ),
                ),
                child: selected.isEmpty
                    ? null
                    : AppLocalizedText(
                        _displayValue(selected),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colorregulartext,
                          fontFamily: Fonts.satoshiRegular,
                          fontSize: Fonts.sizeRegular,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
              ),
            ),
          ),
        ),
        if (lockedNote != null) ...[
          const SizedBox(height: 5),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: AppLocalizedText(
              lockedNote!.tr(),
              style: TextStyle(
                color: colorGreen,
                fontFamily: Fonts.satoshiRegular,
                fontSize: Fonts.sizeRegular,
                height: 1.2,
              ),
            ),
          ),
        ],
        if (errorText != null) ...[
          const SizedBox(height: 5),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: AppLocalizedText(
              errorText!,
              style: TextStyle(
                color: error,
                fontFamily: Fonts.satoshiRegular,
                fontSize: Fonts.sizeRegular,
                height: 1.2,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class KycUploadField extends StatefulWidget {
  const KycUploadField({
    super.key,
    required this.label,
    required this.fileName,
    this.onSelected,
    this.imageUrl,
    this.errorText,
  });
  final String label;
  final String fileName;
  final ValueChanged<XFile>? onSelected;
  final String? imageUrl;
  final String? errorText;

  @override
  State<KycUploadField> createState() => _KycUploadFieldState();
}

class _KycUploadFieldState extends State<KycUploadField> {
  final ImagePicker _picker = ImagePicker();
  XFile? _selectedImage;

  Future<void> _showImageSource() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLocalizedText(
                'choose_image_source'.tr(),
                style: const TextStyle(
                  fontSize: Fonts.sizeRegular,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.camera_alt_outlined, color: colorPrimary),
                title: AppLocalizedText('camera'.tr()),
                onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.photo_library_outlined,
                  color: colorPrimary,
                ),
                title: AppLocalizedText('gallery'.tr()),
                onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null || !mounted) return;

    try {
      final image = await pickPhoto(
        context,
        source,
        picker: _picker,
        imageQuality: 55,
        maxWidth: 1280,
        maxHeight: 1280,
      );
      if (image == null || !mounted) return;
      if (!await _validateImageSize(context, image) || !mounted) return;
      setState(() => _selectedImage = image);
      widget.onSelected?.call(image);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: AppLocalizedText('image_pick_failed'.tr())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final resolvedImageUrl = ImageUrlUtils.resolve(widget.imageUrl);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: _showImageSource,
          borderRadius: BorderRadius.circular(7),
          child: Container(
            width: double.infinity,
            height: 50,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: colorSurface,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: widget.errorText == null
                    ? colorAppBarButtonBorder
                    : error,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppLocalizedText(
                        widget.label.tr(),
                        style: TextStyle(
                          color: colorregulartext,
                          fontFamily: Fonts.satoshiRegular,
                          fontSize: Fonts.sizeRegular,
                          fontWeight: FontWeight.w500,
                          height: 1,
                        ),
                      ),
                      const SizedBox(height: 4),
                      AppLocalizedText(
                        _selectedImage?.name ?? widget.fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colorRegularSubText,
                          fontFamily: Fonts.satoshiRegular,
                          fontSize: Fonts.sizeRegular,
                          fontWeight: FontWeight.w400,
                          height: 1,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_selectedImage != null) ...[
                  const SizedBox(width: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: Image.file(
                      File(_selectedImage!.path),
                      width: 30,
                      height: 30,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Icon(
                        Icons.image_outlined,
                        color: themed(0xFF777777),
                        size: 22,
                      ),
                    ),
                  ),
                ] else if (resolvedImageUrl.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: Image.network(
                      resolvedImageUrl,
                      width: 30,
                      height: 30,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Icon(
                        Icons.image_outlined,
                        color: themed(0xFF777777),
                        size: 22,
                      ),
                    ),
                  ),
                ] else
                  Icon(
                    Icons.camera_alt_outlined,
                    color: themed(0xFF777777),
                    size: 17,
                  ),
              ],
            ),
          ),
        ),
        if (widget.errorText != null) ...[
          const SizedBox(height: 5),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: AppLocalizedText(
              widget.errorText!,
              style: TextStyle(
                color: error,
                fontFamily: Fonts.satoshiRegular,
                fontSize: Fonts.sizeRegular,
                height: 1.2,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class KycProfileImagePicker extends StatefulWidget {
  const KycProfileImagePicker({
    super.key,
    this.onSelected,
    this.initialImageUrl,
  });
  final ValueChanged<XFile>? onSelected;
  final String? initialImageUrl;

  @override
  State<KycProfileImagePicker> createState() => _KycProfileImagePickerState();
}

class _KycProfileImagePickerState extends State<KycProfileImagePicker> {
  final ImagePicker _picker = ImagePicker();
  XFile? _image;

  Future<void> _pick() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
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
    if (source == null || !mounted) return;
    try {
      final selected = await pickPhoto(
        context,
        source,
        picker: _picker,
        imageQuality: 55,
        maxWidth: 1280,
        maxHeight: 1280,
      );
      if (selected == null || !mounted) return;
      if (!await _validateImageSize(context, selected) || !mounted) return;
      // The photo shown to customers must be of the partner's face.
      final face = await FaceCheck.check(selected.path);
      if (!mounted) return;
      final problem = switch (face) {
        FaceCheckResult.noFace => 'profile_photo_no_face',
        FaceCheckResult.severalFaces => 'profile_photo_one_face',
        _ => null,
      };
      if (problem != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: AppLocalizedText(problem.tr())));
        return;
      }
      setState(() => _image = selected);
      widget.onSelected?.call(selected);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: AppLocalizedText('image_pick_failed'.tr())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final resolvedInitialImageUrl = ImageUrlUtils.resolve(
      widget.initialImageUrl,
    );
    return InkWell(
      onTap: _pick,
      customBorder: const CircleBorder(),
      child: Stack(
        alignment: Alignment.bottomRight,
        children: [
          Container(
            width: 112,
            height: 112,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: themed(0xFFE8ECF7),
            ),
            foregroundDecoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: colorsecondary, width: 3),
            ),
            child: _image != null
                ? Image.file(File(_image!.path), fit: BoxFit.cover)
                : resolvedInitialImageUrl.isNotEmpty
                ? Image.network(
                    resolvedInitialImageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => AppIcon(
                      CommonImages.User,
                      size: 52,
                      color: themed(0xFF64708B),
                    ),
                  )
                : AppIcon(
                    CommonImages.User,
                    size: 52,
                    color: themed(0xFF64708B),
                  ),
          ),
          Positioned(
            right: 5,
            bottom: 5,
            child: Container(
              width: 21,
              height: 21,
              decoration: BoxDecoration(
                color: colorsecondary,
                shape: BoxShape.circle,
                border: Border.all(color: colorSurface, width: 1.5),
              ),
              child: const Icon(
                Icons.camera_alt,
                size: 11,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Two-option pill switcher used on the KYC screen
/// ("Manually" / "DigiLocker").
class KycMethodTabs extends StatelessWidget {
  const KycMethodTabs({
    super.key,
    required this.selectedIndex,
    required this.onChanged,
    required this.labels,
    this.icons = const [],
  });

  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final List<String> labels;
  final List<IconData> icons;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colorbackground,
        borderRadius: BorderRadius.circular(DesignMetrics.controlRadius),
        border: Border.all(color: colorAppBarButtonBorder),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: i == selectedIndex ? primaryGradient : null,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (i < icons.length) ...[
                        Icon(
                          icons[i],
                          size: 16,
                          color: i == selectedIndex
                              ? colorWhite
                              : colorRegularSubText,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: AppLocalizedText(
                          labels[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: i == selectedIndex
                              ? AppTextStyles.bold.copyWith(
                                  fontSize: Fonts.sizeRegular + 1,
                                  color: colorWhite,
                                )
                              : AppTextStyles.regular.copyWith(
                                  fontSize: Fonts.sizeRegular + 1,
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Bold section heading with an optional regular description underneath.
class KycSectionTitle extends StatelessWidget {
  const KycSectionTitle({super.key, required this.title, this.description});

  final String title;
  final String? description;

  @override
  Widget build(BuildContext context) {
    // Full width so the heading stays left-aligned inside centred columns.
    return SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppLocalizedText(title, style: AppTextStyles.bold),
          if (description != null) ...[
            const SizedBox(height: 3),
            AppLocalizedText(
              description!,
              style: AppTextStyles.regular.copyWith(height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}

/// A verified KYC document: a field box with its label and the saved photo
/// shown large. Read-only; tapping the photo opens it full screen.
class KycDocumentImageField extends StatelessWidget {
  const KycDocumentImageField({
    super.key,
    required this.label,
    required this.imageUrl,
  });

  /// Already translated.
  final String label;
  final String imageUrl;

  void _open(BuildContext context) => showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          InteractiveViewer(
            child: Image.network(imageUrl, fit: BoxFit.contain),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: IconButton.filledTonal(
              onPressed: () => Navigator.pop(dialogContext),
              icon: const Icon(Icons.close_rounded),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _placeholder(IconData icon, [String? text]) => ColoredBox(
    color: themed(0xFFF2F2F2),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 28, color: colorDarkGrey),
          if (text != null) ...[
            const SizedBox(height: 4),
            AppLocalizedText(
              text,
              style: TextStyle(
                fontSize: Fonts.sizeRegular,
                color: colorRegularSubText,
              ),
            ),
          ],
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => KycDocumentFrame(
    label: label,
    verified: imageUrl.isNotEmpty,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: AspectRatio(
        // Close to an ID card's shape.
        aspectRatio: 1.6,
        child: imageUrl.isEmpty
            ? _placeholder(Icons.image_outlined, 'not_added'.tr())
            : GestureDetector(
                onTap: () => _open(context),
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.cover,
                  loadingBuilder: (context, child, progress) => progress == null
                      ? child
                      : const Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                  errorBuilder: (_, _, _) =>
                      _placeholder(Icons.broken_image_outlined),
                ),
              ),
      ),
    ),
  );
}

/// The field box a KYC document is shown in: its label on top, a green tick
/// when verified, and the document below.
class KycDocumentFrame extends StatelessWidget {
  const KycDocumentFrame({
    super.key,
    required this.label,
    required this.child,
    this.verified = false,
  });

  /// Already translated.
  final String label;
  final Widget child;
  final bool verified;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(
      DesignMetrics.fieldHorizontalPadding,
      10,
      DesignMetrics.fieldHorizontalPadding,
      DesignMetrics.fieldHorizontalPadding,
    ),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(DesignMetrics.fieldRadius),
      border: Border.all(color: colorborder),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: AppLocalizedText(
                label,
                style: TextStyle(
                  fontFamily: Fonts.satoshiRegular,
                  fontSize: Fonts.sizeRegular,
                  color: colorRegularSubText,
                ),
              ),
            ),
            if (verified)
              Icon(Icons.verified_rounded, size: 16, color: colorGreen),
          ],
        ),
        const SizedBox(height: 8),
        child,
      ],
    ),
  );
}

/// "Your KYC isn't complete": the documents still to be verified, on the
/// KYC screen and My Profile. [onAction] adds a Complete KYC button.
class KycPendingNotice extends StatelessWidget {
  const KycPendingNotice({super.key, required this.documents, this.onAction});

  /// e.g. "PAN & Driving Licence", already translated.
  final String documents;
  final VoidCallback? onAction;

  /// Translated names of [keys] ('aadhaar', 'pan', 'driving_licence').
  static String names(List<String> keys) =>
      keys.map((key) => key.tr()).join(' & ');

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('kyc-pending-notice'),
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: themed(0xFFFFF4E5),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: themed(0xFFF2C46D)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.warning_amber_rounded, color: Colors.orange.shade800),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLocalizedText(
                'kyc_pending_title'.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
              const SizedBox(height: 3),
              AppLocalizedText(
                // With the button: "Tap Complete KYC…"; on the KYC screen:
                // "Verify below…".
                (onAction == null
                        ? 'kyc_pending_body'
                        : 'kyc_pending_body_action')
                    .tr(args: [documents]),
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  height: 1.4,
                  color: colorRegularSubText,
                ),
              ),
              if (onAction != null) ...[
                const SizedBox(height: 8),
                FilledButton(
                  key: const ValueKey('kyc-pending-action'),
                  onPressed: onAction,
                  style: FilledButton.styleFrom(
                    backgroundColor: colorsecondary,
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: AppLocalizedText('verify_kyc'.tr()),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}
