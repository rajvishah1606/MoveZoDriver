import 'package:flutter/material.dart';

import '../constants/color_constant.dart';
import '../constants/common_images.dart';

/// Decline on request screens: a square button before Accept, white with a
/// secondary-colour border and image.
class DeclineIconButton extends StatelessWidget {
  const DeclineIconButton({
    super.key,
    required this.onPressed,
    this.size = 46,
    this.borderRadius = 10,
    this.filled = false,
    this.color,
  });

  /// Border and minus of the outlined button; the secondary colour if null.
  final Color? color;

  /// The New Request design: a red square with a white minus.
  final bool filled;

  final VoidCallback? onPressed;

  /// Width and height; match the Accept button's height.
  final double size;
  final double borderRadius;

  static const _red = [Color(0xFFE53935), Color(0xFFB71C1C)];

  @override
  Widget build(BuildContext context) => filled
      ? _filled()
      : SizedBox(
          width: size,
          height: size,
          child: OutlinedButton(
            key: const ValueKey('decline-button'),
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              disabledBackgroundColor: Colors.white,
              padding: EdgeInsets.zero,
              side: BorderSide(
                color: onPressed == null
                    ? (color ?? colorsecondary).withValues(alpha: 0.4)
                    : color ?? colorsecondary,
                width: 1.2,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(borderRadius),
              ),
            ),
            child: Image.asset(
              CommonImages.declineButton,
              width: 20,
              height: 20,
              color: color ?? colorsecondary,
              colorBlendMode: BlendMode.srcIn,
              semanticLabel: 'Decline',
            ),
          ),
        );

  Widget _filled() => Opacity(
    opacity: onPressed == null ? 0.5 : 1,
    child: Material(
      key: const ValueKey('decline-button'),
      borderRadius: BorderRadius.circular(borderRadius),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: _red,
          ),
        ),
        child: InkWell(
          onTap: onPressed,
          child: Center(
            child: Image.asset(
              CommonImages.declineButton,
              width: 20,
              height: 20,
              color: Colors.white,
              colorBlendMode: BlendMode.srcIn,
              semanticLabel: 'Decline',
            ),
          ),
        ),
      ),
    ),
  );
}
