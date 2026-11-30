import 'package:flutter/widgets.dart';

/// An icon from the project's own images ([CommonImages]) instead of a
/// built-in Material icon. Behaves like [Icon]: [size] and [color] default
/// to the surrounding [IconTheme] (so buttons and list tiles colour it), and
/// a single-colour image is tinted with [color].
class AppIcon extends StatelessWidget {
  const AppIcon(
    this.asset, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
  });

  /// A [CommonImages] path.
  final String asset;
  final double? size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final size = this.size ?? theme.size ?? 24;
    final color = this.color ?? theme.color;
    return Semantics(
      label: semanticLabel,
      excludeSemantics: semanticLabel == null,
      child: Image.asset(
        asset,
        width: size,
        height: size,
        fit: BoxFit.contain,
        color: color,
        colorBlendMode: BlendMode.srcIn,
        // A missing image shows as empty space, never a crash.
        errorBuilder: (_, _, _) => SizedBox(width: size, height: size),
      ),
    );
  }
}
