import 'package:flutter/material.dart';

import '../constants/color_constant.dart';
import '../constants/common_font.dart';
import '../constants/design_metrics.dart';
import 'app_localized_text.dart';

/// The app's main action button: the brand gradient, or [color]. Every screen
/// and popup uses it or [MovezoOutlinedButton], so height, corners and label
/// size are always the same. It fills the width it is given; a long label
/// shrinks to stay on one line.
class MovezoPrimaryButton extends StatelessWidget {
  const MovezoPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.arrow_forward_rounded,
    this.leadingIcon,
    this.color,
    this.compact = false,
    this.loading = false,
  });

  final String label;

  /// Null greys the button out and ignores taps.
  final VoidCallback? onPressed;

  /// After the label; null for none.
  final IconData? icon;
  final IconData? leadingIcon;

  /// Replaces the gradient, e.g. red for a destructive action.
  final Color? color;

  /// The smaller button used inside cards.
  final bool compact;

  /// Shows a spinner in place of the label and ignores taps.
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null && !loading;
    return _ButtonSurface(
      onPressed: loading ? null : onPressed,
      compact: compact,
      decoration: BoxDecoration(
        gradient: disabled || color != null ? null : primaryGradient,
        color: disabled ? themed(0xFFBFC5D8) : color,
      ),
      child: _ButtonContent(
        label: label,
        color: Colors.white,
        leading: leadingIcon,
        trailing: icon,
        compact: compact,
        loading: loading,
      ),
    );
  }
}

/// The secondary action beside or instead of a [MovezoPrimaryButton]: the same
/// button with a border.
class MovezoOutlinedButton extends StatelessWidget {
  const MovezoOutlinedButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.leadingIcon,
    this.color,
    this.compact = false,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? leadingIcon;

  /// Label and border colour, e.g. red for a destructive action; dark text in
  /// a blue border by default.
  final Color? color;
  final bool compact;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null && !loading;
    return _ButtonSurface(
      onPressed: loading ? null : onPressed,
      compact: compact,
      decoration: BoxDecoration(
        color: colorSurface,
        border: Border.all(
          color: disabled ? themed(0xFFBFC5D8) : color ?? colorsecondary,
        ),
      ),
      child: _ButtonContent(
        label: label,
        color: disabled ? colorRegularSubText : color ?? colorregulartext,
        leading: leadingIcon,
        compact: compact,
        loading: loading,
      ),
    );
  }
}

/// For a small Material button that is only as wide as its label ("Review" at
/// the end of a row); the others use `compact` above.
final movezoCompactButtonStyle = ButtonStyle(
  minimumSize: const WidgetStatePropertyAll(
    Size(0, DesignMetrics.compactButtonHeight),
  ),
  padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14)),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  textStyle: WidgetStatePropertyAll(_labelStyle(compact: true)),
);

TextStyle _labelStyle({required bool compact}) => TextStyle(
  fontFamily: Fonts.satoshiBold,
  fontFamilyFallback: Fonts.fallback,
  fontSize: compact ? Fonts.sizeRegular : Fonts.sizeBold,
  fontWeight: FontWeight.w700,
);

class _ButtonSurface extends StatelessWidget {
  const _ButtonSurface({
    required this.onPressed,
    required this.compact,
    required this.decoration,
    required this.child,
  });

  final VoidCallback? onPressed;
  final bool compact;
  final BoxDecoration decoration;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(DesignMetrics.buttonRadius);
    return Semantics(
      button: true,
      enabled: onPressed != null,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          width: double.infinity,
          height: compact
              ? DesignMetrics.compactButtonHeight
              : DesignMetrics.controlHeight,
          decoration: decoration.copyWith(borderRadius: radius),
          child: InkWell(
            onTap: onPressed,
            borderRadius: radius,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Center(child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class _ButtonContent extends StatelessWidget {
  const _ButtonContent({
    required this.label,
    required this.color,
    required this.compact,
    required this.loading,
    this.leading,
    this.trailing,
  });

  final String label;
  final Color color;
  final bool compact;
  final bool loading;
  final IconData? leading;
  final IconData? trailing;

  @override
  Widget build(BuildContext context) => loading
      ? SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator(strokeWidth: 2, color: color),
        )
      : FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[
                Icon(leading, size: 18, color: color),
                const SizedBox(width: 8),
              ],
              AppLocalizedText(
                label,
                maxLines: 1,
                style: _labelStyle(compact: compact).copyWith(color: color),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                Icon(trailing, size: 18, color: color),
              ],
            ],
          ),
        );
}
