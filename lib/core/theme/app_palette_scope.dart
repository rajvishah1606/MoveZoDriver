import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_palette.dart';

/// Keeps [AppPalette] on the phone's light/dark setting (or on [mode] when
/// it isn't [ThemeMode.system]) and redraws every screen when it changes,
/// so switching mode mid-trip keeps the open screens and their input.
class AppPaletteScope extends StatefulWidget {
  const AppPaletteScope({super.key, required this.mode, required this.child});
  final ThemeMode mode;
  final Widget child;

  /// Light or dark status bar icons to match the palette.
  static SystemUiOverlayStyle get overlayStyle => AppPalette.isDark
      ? SystemUiOverlayStyle.light
      : SystemUiOverlayStyle.dark;

  @override
  State<AppPaletteScope> createState() => _AppPaletteScopeState();
}

class _AppPaletteScopeState extends State<AppPaletteScope>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _apply();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => _refresh();

  @override
  void didUpdateWidget(AppPaletteScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    }
  }

  /// Applies the brightness; true when it changed.
  bool _apply() {
    final brightness = switch (widget.mode) {
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
      ThemeMode.system =>
        WidgetsBinding.instance.platformDispatcher.platformBrightness,
    };
    final changed = (brightness == Brightness.dark) != AppPalette.isDark;
    AppPalette.setBrightness(brightness);
    return changed;
  }

  void _refresh() {
    if (!mounted || !_apply()) return;
    setState(() {});
    rebuildAllWidgets(context);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
