import 'package:flutter/material.dart';
import 'app_localized_text.dart';
import 'package:flutter/services.dart';

import '../constants/color_constant.dart';
import 'package:movezodriver/core/constants/common_font.dart';

/// The single editable text control used across MoveZo.
class MovezoTextField extends StatelessWidget {
  const MovezoTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.decoration = const InputDecoration(),
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.textAlign = TextAlign.start,
    this.textAlignVertical,
    this.style,
    this.autofocus = false,
    this.readOnly = false,
    this.enabled,
    this.obscureText = false,
    this.maxLength,
    this.maxLines = 1,
    this.minLines,
    this.inputFormatters,
    this.autovalidateMode,
    this.validator,
    this.onChanged,
    this.onTap,
    this.onFieldSubmitted,
    this.autofillHints,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final InputDecoration decoration;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final TextAlign textAlign;
  final TextAlignVertical? textAlignVertical;
  final TextStyle? style;
  final bool autofocus;
  final bool readOnly;
  final bool? enabled;
  final bool obscureText;
  final int? maxLength;
  final int? maxLines;
  final int? minLines;
  final List<TextInputFormatter>? inputFormatters;
  final AutovalidateMode? autovalidateMode;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;
  final ValueChanged<String>? onFieldSubmitted;
  final Iterable<String>? autofillHints;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    focusNode: focusNode,
    decoration: decoration.copyWith(
      labelText: decoration.label == null
          ? localizeUiText(
              decoration.labelText ?? decoration.hintText ?? '',
              context,
            )
          : null,
      floatingLabelBehavior: FloatingLabelBehavior.auto,
      labelStyle: (decoration.labelStyle ?? const TextStyle()).copyWith(
        color: colorregulartext,
        fontSize: Fonts.sizeRegular,
        fontWeight: FontWeight.w500,
      ),
      floatingLabelStyle: (decoration.floatingLabelStyle ?? const TextStyle())
          .copyWith(
            color: colorregulartext,
            fontSize: Fonts.sizeRegular / 0.75,
            fontWeight: FontWeight.w500,
          ),
      hintStyle: (decoration.hintStyle ?? const TextStyle()).copyWith(
        color: colorPlaceHolder,
      ),
      hintText: decoration.hintText == null
          ? null
          : localizeUiText(decoration.hintText!, context),
      errorText: decoration.errorText == null
          ? null
          : localizeUiText(decoration.errorText!, context),
    ),
    keyboardType: keyboardType,
    textInputAction: textInputAction,
    textCapitalization: textCapitalization,
    textAlign: textAlign,
    textAlignVertical:
        textAlignVertical ??
        (maxLines == 1 ? TextAlignVertical.center : TextAlignVertical.top),
    style: style,
    autofocus: autofocus,
    readOnly: readOnly,
    enabled: enabled,
    obscureText: obscureText,
    maxLength: maxLength,
    maxLines: maxLines,
    minLines: minLines,
    inputFormatters: inputFormatters,
    autovalidateMode: autovalidateMode,
    validator: validator == null
        ? null
        : (value) {
            final message = validator!(value);
            return message == null ? null : localizeUiText(message, context);
          },
    onChanged: onChanged,
    onTap: onTap,
    onFieldSubmitted: onFieldSubmitted,
    autofillHints: autofillHints,
  );
}
