part of 'trip_components.dart';

class TripPrimaryButton extends StatelessWidget {
  const TripPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.showArrow = false,
    this.height = 44,
    this.borderRadius = 5,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final bool showArrow;
  final double height;

  /// Capped at 5: buttons never round more than that.
  final double borderRadius;

  double get _radius => borderRadius > 5 ? 5 : borderRadius;

  /// Grey when it can't be pressed (not while loading).
  bool get _disabled => onPressed == null && !loading;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: height,
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: _disabled ? null : primaryGradient,
        color: _disabled ? themed(0xFFBDBDBD) : null,
        borderRadius: BorderRadius.circular(_radius),
      ),
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(_radius),
          ),
        ),
        child: loading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: AppLocalizedText(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: Fonts.satoshiBold,
                        color: Colors.white,
                        fontSize: Fonts.sizeBold,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (showArrow) ...[
                    const SizedBox(width: 10),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ],
                  // if (showArrow) ...[
                  //   const SizedBox(width: 10),
                  //   const Icon(
                  //     Icons.arrow_forward_rounded,
                  //     color: Colors.white,
                  //     size: 20,
                  //   ),
                  // ],
                ],
              ),
      ),
    ),
  );
}
