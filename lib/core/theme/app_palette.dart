import 'package:flutter/widgets.dart';

/// Light/dark switch for the app's colours. The Figma design is light; in
/// dark mode each light colour is mapped to its dark counterpart:
/// backgrounds and borders turn dark, text turns light, and saturated
/// brand/status colours (blue, green, red…) stay as they are.
abstract final class AppPalette {
  static bool _dark = false;
  static bool get isDark => _dark;

  /// Page background, darker than cards in both modes.
  static const _darkBackground = Color(0xFF111215);

  static void setBrightness(Brightness brightness) =>
      _dark = brightness == Brightness.dark;

  /// [light] as designed, or its dark-mode counterpart.
  static Color adapt(Color light) => _dark ? toDark(light) : light;

  /// Page background ([light] is the design's page grey).
  static Color background(Color light) => _dark ? _darkBackground : light;

  static Color toDark(Color c) {
    // Shadows, scrims and tints are drawn over whatever is below them.
    if (c.a < 1) return c;
    final hsl = HSLColor.fromColor(c);
    final l = hsl.lightness;
    final s = hsl.saturation;
    if (l >= 0.8) {
      // Surfaces, fills and dividers: white cards become dark grey, and
      // greyer fills become lighter than the card so they still stand out.
      // The tint keeps the strength it had (near-white stays neutral).
      final dark = 0.13 + (1 - l) * 0.9;
      final chroma = s * 2 * (1 - l);
      return hsl
          .withLightness(dark)
          .withSaturation((chroma / (2 * dark)).clamp(0, 0.5))
          .toColor();
    }
    // Brand and status colours read on dark as designed.
    if (s > 0.45 && l > 0.25) return c;
    // Text, icons and borders: dark becomes light.
    return hsl.withLightness((1 - l).clamp(0, 0.93)).toColor();
  }
}

/// A design colour (`0xAARRGGBB`) that follows the phone's light/dark mode.
Color themed(int argb) => AppPalette.adapt(Color(argb));

/// A near-black design colour that carries white text or icons (fare card,
/// swipe button, chat button). Stays dark, raised above the dark page.
Color themedInk(int argb) =>
    AppPalette.isDark ? const Color(0xFF2E3036) : Color(argb);

/// Card and sheet surface: white in light mode.
Color get colorSurface => themed(0xFFFFFFFF);

/// Rebuilds every widget so colours read from [AppPalette] update in place
/// (routes, scroll positions and form input are kept).
void rebuildAllWidgets(BuildContext context) {
  void rebuild(Element element) {
    element.markNeedsBuild();
    element.visitChildren(rebuild);
  }

  (context as Element).visitChildren(rebuild);
}
