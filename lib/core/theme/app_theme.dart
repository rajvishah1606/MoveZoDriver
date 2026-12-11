import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants/color_constant.dart';
import '../constants/common_font.dart';
import '../constants/design_metrics.dart';
import 'app_palette.dart';

abstract final class MovezoTheme {
  /// The design as drawn in Figma.
  static ThemeData get light => _withPalette(Brightness.light);

  /// The design with [AppPalette]'s dark counterparts of its colours.
  static ThemeData get dark => _withPalette(Brightness.dark);

  /// Builds the theme with the colour tokens resolved for [brightness],
  /// whichever mode the app is currently in.
  static ThemeData _withPalette(Brightness brightness) {
    final current = AppPalette.isDark ? Brightness.dark : Brightness.light;
    AppPalette.setBrightness(brightness);
    try {
      return _build(brightness);
    } finally {
      AppPalette.setBrightness(current);
    }
  }

  static ThemeData _build(Brightness brightness) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: colorLabel,
          brightness: brightness,
          surface: colorbackgroundForBox,
          error: error,
        ).copyWith(
          onSurface: colorregulartext,
          onSurfaceVariant: colorRegularSubText,
        );
    // The seed's dark primary is a pale grey; keep brand-blue buttons.
    final colors = brightness == Brightness.dark
        ? scheme.copyWith(primary: colorsecondary, onPrimary: Colors.white)
        : scheme;

    return ThemeData(
      brightness: brightness,
      useMaterial3: true,
      fontFamily: Fonts.fontFamily,
      fontFamilyFallback: Fonts.fallback,
      colorScheme: colors,
      scaffoldBackgroundColor: colorbackground,
      canvasColor: colorbackground,
      dividerColor: colorborder,
      textTheme: _textTheme(brightness),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        systemOverlayStyle: brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        foregroundColor: colorregulartext,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontFamily: Fonts.fontFamily,
          fontFamilyFallback: Fonts.fallback,
          fontSize: Fonts.sizeBold,
          height: 1,
          fontWeight: FontWeight.w700,
          color: colorregulartext,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colorbackgroundForBox,
        isDense: true,
        errorMaxLines: 3,
        floatingLabelBehavior: FloatingLabelBehavior.auto,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: DesignMetrics.fieldHorizontalPadding,
          vertical: DesignMetrics.fieldVerticalPadding,
        ),
        labelStyle: TextStyle(
          fontSize: Fonts.sizeRegular,
          height: 1,
          fontWeight: FontWeight.w500,
          color: colorregulartext,
        ),
        floatingLabelStyle: TextStyle(
          fontSize: Fonts.sizeRegular / 0.75,
          height: 1,
          fontWeight: FontWeight.w500,
          color: colorregulartext,
        ),
        border: _fieldBorder(colorborder),
        enabledBorder: _fieldBorder(colorborder),
        focusedBorder: _fieldBorder(colorLabel),
        errorBorder: _fieldBorder(error),
        focusedErrorBorder: _fieldBorder(error),
      ),
      cardTheme: CardThemeData(
        color: colorbackgroundForBox,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(
            Radius.circular(DesignMetrics.cardRadius),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        // White text needs a dark bar; the default flips to light in dark
        // mode.
        backgroundColor: brightness == Brightness.dark
            ? const Color(0xFF3A3D45)
            : const Color(0xFF323232),
        contentTextStyle: const TextStyle(
          fontFamily: Fonts.fontFamily,
          fontFamilyFallback: Fonts.fallback,
          fontSize: Fonts.sizeRegular,
          color: Colors.white,
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(10)),
        ),
      ),
      // Buttons never round more than 5 (default Material buttons are pills).
      filledButtonTheme: FilledButtonThemeData(style: _buttonShape),
      elevatedButtonTheme: ElevatedButtonThemeData(style: _buttonShape),
      outlinedButtonTheme: OutlinedButtonThemeData(style: _buttonShape),
      textButtonTheme: TextButtonThemeData(style: _buttonShape),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? colorLabel : colorborder,
        ),
        side: BorderSide(color: colorborder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colorborder,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
    );
  }

  static final _buttonShape = ButtonStyle(
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
      ),
    ),
  );

  static TextTheme _textTheme(Brightness brightness) {
    final foreground = colorregulartext;
    return TextTheme(
      headlineLarge: TextStyle(
        fontFamily: Fonts.fontFamily,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        color: foreground,
      ),
      headlineMedium: TextStyle(
        fontFamily: Fonts.fontFamily,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: foreground,
      ),
      titleLarge: TextStyle(
        fontFamily: Fonts.fontFamily,
        fontSize: Fonts.sizeBold,
        fontWeight: FontWeight.w700,
        color: foreground,
      ),
      titleMedium: TextStyle(
        fontFamily: Fonts.fontFamily,
        fontSize: Fonts.sizeBold,
        fontWeight: FontWeight.w700,
        color: foreground,
      ),
      bodyLarge: TextStyle(
        fontFamily: Fonts.fontFamily,
        fontSize: Fonts.sizeRegular,
        fontWeight: FontWeight.w400,
        color: foreground,
      ),
      bodyMedium: TextStyle(
        fontFamily: Fonts.fontFamily,
        fontSize: Fonts.sizeRegular,
        fontWeight: FontWeight.w400,
        color: foreground,
      ),
      bodySmall: TextStyle(
        fontFamily: Fonts.fontFamily,
        fontSize: Fonts.sizeRegular,
        fontWeight: FontWeight.w400,
        color: colorLabel,
      ),
      labelSmall: TextStyle(
        fontFamily: Fonts.fontFamily,
        fontSize: Fonts.sizeRegular,
        fontWeight: FontWeight.w400,
        color: colorLabel,
      ),
    );
  }

  static OutlineInputBorder _fieldBorder(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(DesignMetrics.fieldRadius),
    borderSide: BorderSide(color: color, width: 1),
  );
}
