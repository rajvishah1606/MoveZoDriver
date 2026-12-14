import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';

/// The fill ends at the marker's centre, including at both track edges.
///
/// Figma: a 3px track with an 11px marker centred on it.
class TripStatusTrack extends StatelessWidget {
  const TripStatusTrack({
    super.key,
    required this.step,
    required this.lastStep,
  });
  final int step;
  final int lastStep;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 11,
    child: LayoutBuilder(
      builder: (context, constraints) {
        const diameter = 11.0;
        final width = constraints.maxWidth;
        final fraction = lastStep > 0
            ? step.clamp(0, lastStep) / lastStep
            : 0.0;
        final left = (width - diameter).clamp(0.0, double.infinity) * fraction;
        return Stack(
          alignment: Alignment.centerLeft,
          children: [
            Container(
              height: 3,
              decoration: BoxDecoration(
                color: themed(0xFFCECECE),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            if (step >= 0) ...[
              Container(
                key: const ValueKey('trip-track-fill'),
                width: left + diameter / 2,
                height: 3,
                decoration: BoxDecoration(
                  color: colorsecondary,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Positioned(
                left: left,
                top: 0,
                child: Container(
                  key: const ValueKey('trip-track-marker'),
                  width: diameter,
                  height: diameter,
                  decoration: BoxDecoration(
                    color: colorsecondary,
                    shape: BoxShape.circle,
                    border: Border.all(color: colorSurface, width: 1.5),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 2,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        );
      },
    ),
  );
}

/// Step names under a [TripStatusTrack]: a check per reached step and its
/// label.
///
/// Figma: each step is a 20px "Check Circle" icon box (a 17px circle) with
/// its label 5px after it, and the steps are spread edge to edge with the
/// free space between them. If the translated labels need a little more
/// room than the row has, the row scales down slightly; if they need much
/// more (narrow phones, long Hindi / Gujarati labels) the icon shrinks and a
/// label wraps to a second line instead of being cut.
class TripStepLabels extends StatelessWidget {
  const TripStepLabels({super.key, required this.labels, required this.step});

  /// Untranslated labels; [AppLocalizedText]-style translation is applied.
  final List<String> labels;

  /// Last reached step; -1 for none.
  final int step;

  /// How much wider than the row the steps may be before the row stops
  /// scaling and starts wrapping instead.
  static const _maxScaleDown = 1.12;

  static const _labelFontSize = Fonts.sizeCaption;

  TextStyle get _labelStyle => TextStyle(
    fontFamily: Fonts.satoshiRegular,
    fontFamilyFallback: Fonts.fallback,
    fontSize: _labelFontSize,
    height: 1.25,
    color: colorRegularSubText,
  );

  Widget _icon(int i, double box) {
    final circle = box * 0.85;
    // Figma "Check Circle": an icon box holding a circle.
    return SizedBox(
      width: box,
      height: box,
      child: Center(
        child: Container(
          width: circle,
          height: circle,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: i <= step ? colorsecondary : colorSurface,
            border: Border.all(
              color: i <= step ? colorsecondary : themed(0xFFA9AAAC),
              width: 1.2,
            ),
          ),
          child: i <= step
              ? Icon(Icons.check, color: Colors.white, size: circle - 6)
              : null,
        ),
      ),
    );
  }

  Widget _step(
    int i, {
    required double box,
    required double gap,
    bool wrap = false,
  }) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      _icon(i, box),
      SizedBox(width: gap),
      if (wrap)
        Flexible(
          child: AppLocalizedText(
            labels[i],
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: _labelStyle,
          ),
        )
      else
        AppLocalizedText(labels[i], maxLines: 1, style: _labelStyle),
    ],
  );

  /// Width the steps need on one line each, at icon [box] and [gap].
  double _naturalWidth(BuildContext context, double box, double gap) {
    var total = 0.0;
    for (final label in labels) {
      final painter = TextPainter(
        text: TextSpan(
          text: localizeUiText(label, context),
          style: _labelStyle,
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      total += box + gap + painter.width;
    }
    return total;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final natural = _naturalWidth(context, 20, 5);
      final available = constraints.maxWidth;
      if (natural <= available * _maxScaleDown) {
        final row = SizedBox(
          width: natural > available ? natural : available,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < labels.length; i++) _step(i, box: 20, gap: 5),
            ],
          ),
        );
        return natural > available
            ? FittedBox(fit: BoxFit.scaleDown, child: row)
            : row;
      }
      // Too wide even when scaled: a smaller icon, and labels may wrap.
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var i = 0; i < labels.length; i++)
            Flexible(child: _step(i, box: 16, gap: 3, wrap: true)),
        ],
      );
    },
  );
}
