part of 'trip_components.dart';

/// The trip screen's main actions, pinned to the bottom so they stay in
/// view while the page scrolls (use as `Scaffold.bottomNavigationBar`).
class TripBottomBar extends StatelessWidget {
  const TripBottomBar({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    key: const ValueKey('trip-bottom-bar'),
    decoration: BoxDecoration(
      color: colorbackground,
      border: Border(top: BorderSide(color: colorAppBarButtonBorder)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(25, 10, 25, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}
