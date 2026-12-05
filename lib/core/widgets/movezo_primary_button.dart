import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:flutter/material.dart';

import '../constants/color_constant.dart';
import '../constants/common_font.dart';
import '../constants/design_metrics.dart';

class MovezoPrimaryButton extends StatelessWidget {
  const MovezoPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.arrow_forward_rounded,
    this.height = DesignMetrics.controlHeight,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: onPressed == null && !loading ? null : primaryGradient,
          color: onPressed == null && !loading ? themed(0xFFBFC5D8) : null,
          borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
        ),
        child: ElevatedButton(
          onPressed: loading ? null : onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            foregroundColor: colorWhite,
            disabledBackgroundColor: Colors.transparent,
            disabledForegroundColor: colorWhite,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (loading) ...[
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: AppLocalizedText(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w700,
                    fontFamily: Fonts.satoshiBold,
                    height: 1,
                  ),
                ),
              ),
              if (icon != null && !loading) ...[
                const SizedBox(width: 6),
                Icon(icon, size: 20),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
