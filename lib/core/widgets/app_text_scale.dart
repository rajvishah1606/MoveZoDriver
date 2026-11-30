import 'package:flutter/widgets.dart';

/// Keeps text as designed, whatever the phone's font settings: the font-size
/// slider and "Bold text" are ignored. (The font itself is the bundled
/// Satoshi, set by the theme.)
class AppTextScale extends StatelessWidget {
  const AppTextScale({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.noScaling, boldText: false),
    child: child,
  );
}
