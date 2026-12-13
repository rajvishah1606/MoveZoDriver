import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/core/theme/app_palette.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import '../../../core/constants/design_metrics.dart';

class TripSwipeButton extends StatefulWidget {
  const TripSwipeButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.lightHandle = false,
  });

  final String label;
  final Future<void> Function()? onPressed;
  final bool loading;

  /// A white handle with blue arrows (the new-request popup), not black.
  final bool lightHandle;

  @override
  State<TripSwipeButton> createState() => _TripSwipeButtonState();
}

class _TripSwipeButtonState extends State<TripSwipeButton> {
  double _position = 0;
  bool _submitting = false;
  bool get _enabled =>
      !widget.loading && !_submitting && widget.onPressed != null;

  Future<void> _confirm() async {
    if (!_enabled) return;
    setState(() => _submitting = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
          _position = 0;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final travel = (constraints.maxWidth - 52).clamp(0.0, double.infinity);
      final busy = widget.loading || _submitting;
      return Semantics(
        label: localizeUiText('Swipe to ${widget.label}', context),
        button: true,
        enabled: _enabled,
        onIncrease: _enabled ? _confirm : null,
        child: SizedBox(
          height: 48,
          width: double.infinity,
          child: DecoratedBox(
            decoration: BoxDecoration(
              // Grey when it can't be swiped (not while loading).
              gradient: !busy && widget.onPressed == null
                  ? null
                  : LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [themed(0xFF1648FF), themed(0xFF262AC1)],
                    ),
              color: !busy && widget.onPressed == null
                  ? themed(0xFFBDBDBD)
                  : null,
              borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  child: Container(
                    key: const ValueKey('swipe-black-fill'),
                    width: (_position + 52).clamp(0.0, constraints.maxWidth),
                    decoration: BoxDecoration(
                      // The trail behind the handle as it is swiped.
                      color: widget.lightHandle
                          ? Colors.white.withValues(
                              alpha: _position > 0 ? 0.2 : 0,
                            )
                          : themedInk(0xFF191919),
                      borderRadius: BorderRadius.circular(
                        DesignMetrics.buttonRadius,
                      ),
                    ),
                  ),
                ),
                if (busy)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 56),
                    // One line, smaller on a narrow phone with large text.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: AppLocalizedText(
                        widget.label,
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: Fonts.sizeBold,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: _position.clamp(0.0, travel),
                  top: 2,
                  bottom: 2,
                  child: GestureDetector(
                    onHorizontalDragUpdate: _enabled && travel > 0
                        ? (details) {
                            setState(
                              () => _position = (_position + details.delta.dx)
                                  .clamp(0.0, travel),
                            );
                          }
                        : null,
                    onHorizontalDragEnd: _enabled
                        ? (_) {
                            if (travel > 0 && _position >= travel * 0.9) {
                              _confirm();
                            } else {
                              setState(() => _position = 0);
                            }
                          }
                        : null,
                    onHorizontalDragCancel: () => setState(() => _position = 0),
                    child: Container(
                      width: 48,
                      margin: EdgeInsets.only(left: widget.lightHandle ? 2 : 0),
                      decoration: BoxDecoration(
                        color: widget.lightHandle
                            ? Colors.white
                            : themedInk(0xFF191919),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Icon(
                        Icons.keyboard_double_arrow_right,
                        color: widget.lightHandle
                            ? const Color(0xFF1648FF)
                            : Colors.white,
                        size: 27,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
