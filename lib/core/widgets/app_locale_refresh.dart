import 'package:flutter/widgets.dart';

/// Redraws every screen as soon as the language changes.
///
/// Most text is translated with `'key'.tr()`, which does not subscribe a
/// widget to the locale: without this, screens already built (the other tabs,
/// the screens underneath) keep the old language until something else
/// rebuilds them. Nothing is recreated, so each screen keeps its state.
///
/// Must sit below the app's [Localizations] (MaterialApp's `builder`), which
/// changes locale only once the new translations are loaded.
class AppLocaleRefresh extends StatefulWidget {
  const AppLocaleRefresh({super.key, required this.child});
  final Widget child;

  @override
  State<AppLocaleRefresh> createState() => _AppLocaleRefreshState();
}

class _AppLocaleRefreshState extends State<AppLocaleRefresh> {
  Locale? _locale;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.localeOf(context);
    final changed = _locale != null && _locale != locale;
    _locale = locale;
    if (!changed) return;
    // After this frame: widgets can't all be marked while it is building.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) (context as Element).visitChildren(_rebuild);
    });
  }

  static void _rebuild(Element element) {
    element.markNeedsBuild();
    element.visitChildren(_rebuild);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
